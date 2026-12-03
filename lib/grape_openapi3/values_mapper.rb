# frozen_string_literal: true

module GrapeOpenapi3
  # Maps a Grape `values:` option (params or entity documentation) to OpenAPI
  # schema keywords.
  #
  #   1..100                       → { "minimum" => 1, "maximum" => 100 }
  #   (0.5..) / (..30)             → { "minimum" => 0.5 } / { "maximum" => 30 }
  #   %w[a b]                      → { "enum" => ["a", "b"] }
  #   -> { %w[a b] }               → { "enum" => ["a", "b"] }  (lazy list, evaluated)
  #   ->(v) { v.size < 3 }         → {}                         (validator, not a list)
  #   { value: 1..5, message: "" } → { "minimum" => 1, "maximum" => 5 }
  class ValuesMapper
    def self.call(values)
      new(values).call
    end

    # BigDecimal and Rational serialize as JSON *strings* ("0.0"); OpenAPI
    # keywords need numbers. Whole values become Integer, the rest Float.
    def self.json_number(value)
      return value if !value.is_a?(Numeric) || value.is_a?(Integer) || value.is_a?(Float)

      value == value.to_i ? value.to_i : value.to_f
    end

    def initialize(values)
      @values = values
    end

    def call
      case @values
      when nil   then {}
      when Range then range_keywords
      when Proc  then proc_keywords
      when Hash  then self.class.call(@values[:value] || @values["value"])
      else            { "enum" => Array(@values).map { |v| self.class.json_number(v) } }
      end
    end

    private

    def range_keywords
      first = @values.begin
      last  = @values.end

      # Non-numeric ranges ("a".."c") have no min/max — list them when finite.
      unless [first, last].compact.all?(Numeric)
        return first && last ? { "enum" => @values.to_a } : {}
      end

      keywords = {}
      keywords["minimum"] = self.class.json_number(first) unless first.nil?
      unless last.nil?
        keywords["maximum"] = self.class.json_number(last)
        keywords["exclusiveMaximum"] = true if @values.exclude_end?
      end
      keywords
    end

    # Only a zero-arity proc returns the list of allowed values; a proc taking
    # an argument is a validator and cannot be expressed in the schema.
    def proc_keywords
      return {} unless @values.arity.zero?

      self.class.call(@values.call)
    rescue StandardError
      {}
    end
  end
end
