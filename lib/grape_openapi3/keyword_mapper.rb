# frozen_string_literal: true

module GrapeOpenapi3
  # Maps schema keywords from a `documentation:` hash (entity exposures and
  # params) to OpenAPI. Both snake_case and camelCase keys are accepted:
  #   documentation: { min_length: 3, pattern: /\A[a-z]+\z/, read_only: true }
  #
  # Returns [scalar, own]:
  #   scalar → keywords for the value schema (the items of an array of scalars)
  #   own    → keywords for the property itself
  class KeywordMapper
    SCALAR = {
      "minLength"  => %i[min_length minLength],
      "maxLength"  => %i[max_length maxLength],
      "multipleOf" => %i[multiple_of multipleOf],
    }.freeze

    OWN = {
      "minItems"    => %i[min_items minItems],
      "maxItems"    => %i[max_items maxItems],
      "uniqueItems" => %i[unique_items uniqueItems],
      "readOnly"    => %i[read_only readOnly],
      "writeOnly"   => %i[write_only writeOnly],
      "deprecated"  => %i[deprecated],
    }.freeze

    def self.call(doc)
      doc ||= {}
      scalar  = pick(doc, SCALAR)
      pattern = pattern(doc[:pattern] || doc["pattern"])
      scalar["pattern"] = pattern if pattern

      [scalar, pick(doc, OWN)]
    end

    # Ruby Regexp → ECMA-262 pattern string (what OpenAPI expects).
    # Converts the Ruby-only anchors \A, \z, \Z; returns nil for an
    # extended-mode (/x) regexp, whose whitespace and comments ECMA can't read.
    def self.pattern(value)
      value = value[:value] || value["value"] if value.is_a?(Hash)

      case value
      when Regexp
        return nil if value.options.anybits?(Regexp::EXTENDED)

        value.source.gsub("\\A", "^").gsub(/\\[zZ]/, "$")
      when String
        value
      end
    end

    def self.pick(doc, table)
      table.each_with_object({}) do |(keyword, keys), out|
        key = keys.find { |k| doc.key?(k) || doc.key?(k.to_s) }
        next unless key

        value = doc.key?(key) ? doc[key] : doc[key.to_s]
        out[keyword] = value unless value.nil?
      end
    end
    private_class_method :pick
  end
end
