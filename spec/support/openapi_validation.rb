# frozen_string_literal: true

require "json"
require "json_schemer"

# Structural checks for a generated OpenAPI 3.0 document.
#
#   OpenapiValidation.errors(doc)  # → [] when the document is valid
#
# Covers three layers:
#   1. The official OpenAPI 3.0 meta-schema (via json_schemer).
#   2. Rules the meta-schema cannot express: unique operationIds,
#      every $ref resolves, path templates match declared path params.
#   3. Response sanity: every operation has a 2xx response, every response
#      has a non-empty description, 204/304 carry no body.
module OpenapiValidation
  HTTP_METHODS = %w[get put post delete options head patch trace].freeze

  module_function

  def errors(doc)
    # Round-trip through JSON so symbols/classes that leaked into the hash
    # surface as validation errors instead of being silently accepted.
    json = JSON.parse(JSON.generate(doc))

    meta_schema_errors(json) +
      operation_id_errors(json) +
      ref_errors(json) +
      path_param_errors(json) +
      response_errors(json)
  end

  def meta_schema_errors(json)
    JSONSchemer.openapi(json).validate.map do |e|
      "meta-schema: #{e['data_pointer']} #{e['error']}"
    end
  end

  def operation_id_errors(json)
    ids = operations(json).map { |_, _, op| op["operationId"] }.compact
    ids.tally.select { |_, n| n > 1 }.map { |id, n| "operationId #{id.inspect} used #{n} times" }
  end

  def ref_errors(json)
    refs(json).uniq.filter_map do |ref|
      next "external $ref not supported: #{ref}" unless ref.start_with?("#/")

      # split with -1 keeps a trailing empty token, so "#/components/schemas/" can't resolve to the map itself
      tokens = ref.delete_prefix("#/").split("/", -1).map { |t| t.gsub("~1", "/").gsub("~0", "~") }
      "unresolved $ref: #{ref}" if json.dig(*tokens).nil?
    end
  end

  def path_param_errors(json)
    operations(json).flat_map do |path, method, op|
      templated = path.scan(/\{(\w+)\}/).flatten.sort
      declared  = Array(op["parameters"]).select { |p| p["in"] == "path" }.map { |p| p["name"] }.sort
      templated == declared ? [] : ["#{method.upcase} #{path}: path params #{declared} != template #{templated}"]
    end
  end

  def response_errors(json)
    operations(json).flat_map do |path, method, op|
      label     = "#{method.upcase} #{path}"
      responses = op["responses"] || {}
      problems  = []

      problems << "#{label}: no 2xx response" unless responses.keys.any? { |c| c.start_with?("2") }

      responses.each do |code, resp|
        desc = resp["description"].to_s.strip
        problems << "#{label} #{code}: empty description" if desc.empty?
        problems << "#{label} #{code}: must not have a body" if %w[204 304].include?(code) && resp.key?("content")
      end

      problems
    end
  end

  def operations(json)
    (json["paths"] || {}).flat_map do |path, item|
      item.select { |m, _| HTTP_METHODS.include?(m) }.map { |m, op| [path, m, op] }
    end
  end

  def refs(node, acc = [])
    case node
    when Hash
      acc << node["$ref"] if node["$ref"].is_a?(String)
      node.each_value { |v| refs(v, acc) }
    when Array
      node.each { |v| refs(v, acc) }
    end
    acc
  end
end
