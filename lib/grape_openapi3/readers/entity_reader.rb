# frozen_string_literal: true

module GrapeOpenapi3
  module Readers
    # Reads Grape::Entity subclasses and converts them to OpenAPI 3.0 schema objects.
    #
    # Maintains an internal registry so that:
    #   - Each entity class is only processed once
    #   - Circular references are broken (placeholder set before recursing)
    #   - Nested entities (using: SomeEntity) become $ref pointers
    #
    # Schema naming (collision-free):
    #   By default each schema is named after the entity's last namespace segment
    #   (e.g. "MenteeResponse"). When two DIFFERENT entity classes share that short
    #   name, #prepare disambiguates them deterministically using the shortest
    #   namespace suffix that makes them unique (e.g. "Mentors_MenteeResponse" vs
    #   "Kids_MenteeResponse"). Names are stable regardless of registration order.
    #
    # Usage:
    #   reader = EntityReader.new(separator: "_")
    #   reader.prepare([RootEntityA, RootEntityB])  # optional but recommended
    #   name = reader.register(MyEntity)            # → schema name, adds to schemas
    #   reader.schemas                              # → { "MyEntity" => { ... } }
    class EntityReader
      REPRESENT_EXPOSURE = "Grape::Entity::Exposure::RepresentExposure"

      attr_reader :schemas

      def initialize(separator: "_", diagnostics: Diagnostics.new)
        @schemas     = {}
        @separator   = separator
        @diagnostics = diagnostics
        @name_map    = {} # full Ruby class name => assigned schema name
      end

      # Walk the entity graph reachable from the given root entities and assign a
      # stable, collision-free schema name to every entity. Call before #register.
      def prepare(root_entities)
        all = []
        Array(root_entities).each { |e| collect(resolve_class(e), all) }
        @name_map = build_name_map(all)
        self
      end

      # Register an entity class and return its schema name.
      # Safe to call multiple times with the same class.
      def register(entity_class)
        entity_class = resolve_class(entity_class)
        return nil unless entity_class.respond_to?(:root_exposures)

        name = schema_name(entity_class)
        return name if @schemas.key?(name)

        @schemas[name] = nil   # break circular refs before recursing
        @schemas[name] = build_schema(entity_class)
        name
      end

      private

      # --- name assignment -------------------------------------------------

      def collect(entity_class, acc)
        return unless entity_class.respond_to?(:root_exposures)
        return if acc.include?(entity_class)

        acc << entity_class
        collect_exposures(entity_class.root_exposures, acc, [entity_class])
      end

      # Walks block exposures and merged entities too: a merged entity gets no
      # schema of its own, but the entities IT references still do.
      def collect_exposures(exposures, acc, merging)
        exposures.each do |exposure|
          if exposure.nesting?
            collect_exposures(exposure.nested_exposures, acc, merging)
          elsif represent_exposure?(exposure)
            nested = resolve_class(exposure.using_class_name)
            next unless nested.respond_to?(:root_exposures)

            if exposure.for_merge
              next if merging.include?(nested)

              collect_exposures(nested.root_exposures, acc, merging + [nested])
            else
              collect(nested, acc)
            end
          end
        end
      end

      def build_name_map(classes)
        map = {}
        classes.group_by { |c| short_name(c) }.each_value do |group|
          if group.size == 1
            map[group.first.name] = short_name(group.first)
          else
            disambiguate(group).each { |full, name| map[full] = name }
          end
        end
        map
      end

      # Pick the shortest trailing namespace suffix that makes every class in the
      # colliding group unique. Deterministic — depends only on class names.
      def disambiguate(group)
        parts = group.to_h { |c| [c.name, c.name.to_s.split("::")] }
        depth = 2
        loop do
          names = parts.transform_values { |segs| segs.last(depth).join(@separator) }
          break names if names.values.uniq.size == names.size
          break names if parts.values.all? { |segs| segs.size <= depth }

          depth += 1
        end
      end

      def short_name(entity_class)
        entity_class.name.to_s.split("::").last
      end

      def schema_name(entity_class)
        @name_map[entity_class.name] || short_name(entity_class)
      end

      # --- schema building -------------------------------------------------

      def build_schema(entity_class)
        object_schema(entity_class.root_exposures, [entity_class], schema_name(entity_class))
      end

      # Object schema for a list of exposures — an entity's root exposures or the
      # children of a block exposure. `merging` guards against merge cycles;
      # `owner` names the object in strict-mode reports ("Entity.block").
      def object_schema(exposures, merging, owner)
        properties = {}
        required   = []
        exposures.each { |exposure| add_exposure(exposure, properties, required, merging, owner) }

        schema = { "type" => "object", "properties" => properties }
        schema["required"] = required unless required.empty?
        schema
      end

      def add_exposure(exposure, properties, required, merging, owner)
        return merge_exposure(exposure, properties, required, merging, owner) if exposure.for_merge

        key = exposure.key(nil).to_s
        doc = exposure.documentation || {}

        prop     = build_property(exposure, doc, merging, "#{owner}.#{key}")
        ref_like = prop.key?("$ref")
        scalar_keywords, own_keywords = KeywordMapper.call(doc)

        # OpenAPI 3.0: $ref cannot have sibling properties. A nullable $ref becomes
        # anyOf [$ref, null] — `nullable` only widens a `type` in the same schema
        # (3.0.3), so `allOf + nullable` would still reject null. Any other sibling
        # (description, readOnly…) just wraps the $ref in allOf.
        if ref_like && doc[:nullable]
          prop = { "anyOf" => [prop, null_schema] }
        elsif ref_like && (!doc[:desc].nil? || own_keywords.any?)
          prop = { "allOf" => [prop] }
        end

        # enum/format/example/min/max only apply to value schemas, never to $refs
        apply_keywords(prop, doc, scalar_keywords) unless ref_like

        prop.merge!(own_keywords)
        prop["description"] = doc[:desc].to_s unless doc[:desc].nil?
        prop["nullable"]    = true             if doc[:nullable] && !ref_like

        properties[key] = prop
        # A conditional exposure (if:/unless:) can be absent, so it is never required.
        required << key if doc[:required] && !exposure.conditional?
      end

      # `merge: true` flattens the exposed fields into the parent object instead of
      # nesting them under the exposure's key.
      # Merged fields land in the parent, so they are reported under its name.
      def merge_exposure(exposure, properties, required, merging, owner)
        source = merge_source(exposure, merging, owner)
        return unless source

        properties.merge!(source["properties"])
        required.concat(Array(source["required"])) unless exposure.conditional?
      end

      def merge_source(exposure, merging, owner)
        return object_schema(exposure.nested_exposures, merging, owner) if exposure.nesting?
        return nil unless represent_exposure?(exposure)

        nested = resolve_class(exposure.using_class_name)
        return nil if !nested.respond_to?(:root_exposures) || merging.include?(nested)

        object_schema(nested.root_exposures, merging + [nested], owner)
      end

      # Attach OpenAPI value keywords from the entity's documentation hash.
      #   enum (or values), format, minimum, maximum → the scalar schema
      #     (the array's items when it's an array of scalars, otherwise the prop)
      #     values: also takes a Range or a lazy proc (see ValuesMapper)
      #     min_length, max_length, pattern, multiple_of (see KeywordMapper)
      #   default, example → the property itself
      def apply_keywords(prop, doc, scalar_keywords)
        scalar = scalar_target(prop)

        if scalar
          scalar.merge!(ValuesMapper.call(doc[:enum] || doc[:values]))
          scalar.merge!(scalar_keywords)
          scalar["format"]  = doc[:format].to_s if doc[:format]
          scalar["minimum"] = ValuesMapper.json_number(doc[:minimum]) unless doc[:minimum].nil?
          scalar["maximum"] = ValuesMapper.json_number(doc[:maximum]) unless doc[:maximum].nil?
        end

        prop["default"] = doc[:default] unless doc[:default].nil?
        prop["example"] = doc[:example] unless doc[:example].nil?
      end

      # OpenAPI 3.0 has no `type: null`; this is the 3.0 way to accept only null.
      def null_schema
        { "type" => "object", "nullable" => true, "enum" => [nil] }
      end

      # The schema that scalar keywords belong to, or nil when there is none
      # (e.g. an array of $refs). For an array of scalars it is the `items` schema.
      def scalar_target(prop)
        return nil if prop.key?("$ref") || prop.key?("allOf") || prop.key?("anyOf")

        if prop["type"] == "array"
          items = prop["items"]
          items.is_a?(Hash) && !items.key?("$ref") ? items : nil
        else
          prop
        end
      end

      def build_property(exposure, doc, merging, location)
        if exposure.nesting?
          # Block exposure: `expose :stats do ... end` → inline object schema
          object_schema(exposure.nested_exposures, merging, location)
        elsif represent_exposure?(exposure)
          ref = entity_ref(exposure, location)
          doc[:is_array] ? { "type" => "array", "items" => ref } : ref
        else
          scalar_property(doc[:type], location)
        end
      end

      # $ref to the `using:` entity; a plain object when it cannot be resolved
      # (a $ref to a missing schema would make the whole document invalid).
      def entity_ref(exposure, location)
        nested_name = register(resolve_class(exposure.using_class_name))
        return { "$ref" => "#/components/schemas/#{nested_name}" } if nested_name

        @diagnostics.report(location, "using: #{exposure.using_class_name} cannot be resolved — documented as object")
        { "type" => "object" }
      end

      def scalar_property(type, location)
        if type.nil?
          @diagnostics.report(location, "no documentation type — documented as string")
        elsif (unknown = TypeMapper.unknown_type(type))
          @diagnostics.report(location, "unknown type #{unknown} — documented as string")
        end

        TypeMapper.call(type || String)
      end

      def represent_exposure?(exposure)
        exposure.class.name == REPRESENT_EXPOSURE
      end

      def resolve_class(name_or_class)
        return name_or_class if name_or_class.is_a?(Class)

        Object.const_get(name_or_class.to_s)
      rescue NameError
        nil
      end
    end
  end
end
