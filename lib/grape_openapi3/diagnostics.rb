# frozen_string_literal: true

module GrapeOpenapi3
  # Raised by `generate(..., strict: true)` when the API has documentation gaps.
  class StrictModeError < Error
    attr_reader :issues

    def initialize(issues)
      @issues = issues
      super("OpenAPI documentation has #{issues.size} gap(s):\n  #{issues.join("\n  ")}")
    end
  end

  # Collects documentation gaps — every place where the generator had to guess
  # (untyped exposure or param, unknown type, unresolvable entity, 200 without
  # a schema) — and reports them according to the `strict:` mode:
  #   false  → ignore (default)
  #   :warn  → one warning per gap on stderr
  #   true / :raise → raise StrictModeError listing all of them
  class Diagnostics
    MODES = [nil, false, true, :warn, :raise].freeze

    attr_reader :issues

    def initialize(mode = false)
      raise ArgumentError, "strict: must be one of false, true, :warn, :raise (got #{mode.inspect})" unless MODES.include?(mode)

      @mode   = mode
      @issues = []
    end

    def report(location, message)
      issue = "#{location}: #{message}"
      @issues << issue unless @issues.include?(issue)
    end

    def finish!
      return if @issues.empty?

      case @mode
      when :warn        then @issues.each { |issue| warn "[grape_openapi3] #{issue}" }
      when true, :raise then raise StrictModeError, @issues
      end
    end
  end
end
