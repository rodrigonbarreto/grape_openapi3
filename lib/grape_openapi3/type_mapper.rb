# frozen_string_literal: true

module GrapeOpenapi3
  # Maps Ruby/Grape types to OpenAPI 3.0 schema hashes.
  # Handles Class objects, Array types like [String], and boolean markers.
  class TypeMapper
    BOOLEAN_CLASS_NAMES = %w[Boolean Grape::API::Boolean].freeze

    PRIMITIVES = {
      "String"     => { "type" => "string" },
      "Symbol"     => { "type" => "string" },
      "Integer"    => { "type" => "integer" },
      "Float"      => { "type" => "number", "format" => "float" },
      "BigDecimal" => { "type" => "number", "format" => "double" },
      "Numeric"    => { "type" => "number" },
      "Date"       => { "type" => "string", "format" => "date" },
      "DateTime"   => { "type" => "string", "format" => "date-time" },
      "Time"       => { "type" => "string", "format" => "date-time" },
      "TrueClass"  => { "type" => "boolean" },
      "FalseClass" => { "type" => "boolean" },
      "File"       => { "type" => "string", "format" => "binary" },
      "Hash"       => { "type" => "object" },
      "Array"      => { "type" => "array", "items" => {} },
      # OpenAPI type names, as often written in grape-swagger style docs
      "string"     => { "type" => "string" },
      "integer"    => { "type" => "integer" },
      "number"     => { "type" => "number" },
      "object"     => { "type" => "object" },
      "array"      => { "type" => "array", "items" => {} },
    }.freeze

    def self.call(type)
      new(type).call
    end

    # The name of the first type the mapper does not know (and would fall back
    # to string for), or nil when every type is known. Used by strict mode.
    def self.unknown_type(type)
      new(type).unknown_type
    end

    def unknown_type
      return nil if boolean?
      return @type.filter_map { |t| TypeMapper.unknown_type(t) }.first       if @type.is_a?(Array)
      return string_list.filter_map { |t| TypeMapper.unknown_type(t) }.first if string_list

      name = type_name(@type)
      name == "JSON" || PRIMITIVES.key?(name) ? nil : name
    end

    def initialize(type)
      @type = type
    end

    # Grape's JSON type accepts a Hash or an Array of Hashes.
    JSON_SCHEMA = {
      "oneOf" => [{ "type" => "object" }, { "type" => "array", "items" => { "type" => "object" } }],
    }.freeze

    def call
      return { "type" => "boolean" } if boolean?
      return list_schema(@type)       if @type.is_a?(Array)
      return list_schema(string_list) if string_list

      name = type_name(@type)
      return deep_dup(JSON_SCHEMA) if name == "JSON"

      (PRIMITIVES[name] || { "type" => "string" }).dup
    end

    private

    def boolean?
      return true if @type == :boolean || @type == "boolean"

      BOOLEAN_CLASS_NAMES.include?(type_name(@type))
    end

    def type_name(type)
      type.is_a?(Module) ? type.name.to_s : type.to_s
    end

    # Grape serializes list types to strings in route.params:
    # "[String]" → ["String"], "[Integer, String]" → ["Integer", "String"]
    def string_list
      return @string_list if defined?(@string_list)

      match = @type.is_a?(String) && @type.match(/\A\[(.*)\]\z/)
      @string_list = match && match[1].split(",").map(&:strip).reject(&:empty?)
    end

    # [A]       → array of A (Array[JSON] → array of objects)
    # [A, B, …] → oneOf, Grape's variant ("multiple types") declaration
    def list_schema(types)
      return { "oneOf" => types.map { |t| TypeMapper.call(t) } } if types.size > 1

      inner = types.first
      items = if inner.nil?                    then {}
              elsif type_name(inner) == "JSON" then { "type" => "object" }
              else                                  TypeMapper.call(inner)
              end
      { "type" => "array", "items" => items }
    end

    def deep_dup(schema)
      Marshal.load(Marshal.dump(schema))
    end
  end
end
