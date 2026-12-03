require "json_schemer"

# Validates real API responses against the OpenAPI document that
# GrapeOpenapi3 generates for V1::Base (the one served at /api/v1/openapi).
#
#   expect(response).to match_openapi_contract("get", "/api/v1/products/{id}")
#
# Strict: every documented object gets `additionalProperties: false` here (in
# the test copy only), so a field the API returns but its entity does not
# declare fails the spec too.
module OpenapiContract
  module_function

  def document
    @document ||= strict!(JSON.parse(JSON.generate(V1::OpenapiDocument.build("http://www.example.com"))))
  end

  def operations
    document["paths"].flat_map { |path, item| item.keys.map { |method| [method, path] } }
  end

  # → [] when the response matches the documented contract.
  def errors(method, template, status, body)
    operation = document.dig("paths", template, method)
    return ["#{method.upcase} #{template} is not documented"] unless operation

    documented = operation["responses"][status.to_s]
    unless documented
      return ["#{method.upcase} #{template} returned #{status}, documented: #{operation['responses'].keys.join(', ')}"]
    end

    content = documented["content"]
    if content.nil?
      return body.to_s.strip.empty? ? [] : ["#{status} documents no body but got: #{body.to_s[0, 200]}"]
    end

    pointer = "#/paths/#{escape(template)}/#{method}/responses/#{status}/content/#{escape(content.keys.first)}/schema"
    schemer.ref(pointer).validate(JSON.parse(body)).map do |error|
      "#{error['data_pointer'].presence || '(root)'}: #{error['error']}"
    end
  rescue JSON::ParserError
    ["#{status} body is not JSON: #{body.to_s[0, 200]}"]
  end

  def schemer
    @schemer ||= JSONSchemer.openapi(document)
  end

  # JSON-pointer token, percent-encoded for use in a URI fragment ({id} → %7Bid%7D).
  def escape(token)
    token.gsub("~", "~0").gsub("/", "~1").gsub("{", "%7B").gsub("}", "%7D")
  end

  def strict!(node)
    case node
    when Hash
      node["additionalProperties"] = false if node["properties"].is_a?(Hash) && !node.key?("additionalProperties")
      node.each_value { |v| strict!(v) }
    when Array
      node.each { |v| strict!(v) }
    end
    node
  end
end

RSpec::Matchers.define :match_openapi_contract do |method, template|
  match do |response|
    @errors = OpenapiContract.errors(method, template, response.status, response.body)
    @errors.empty?
  end

  failure_message do |response|
    "expected #{method.upcase} #{template} (#{response.status}) to match the OpenAPI contract:\n  " \
      "#{@errors.join("\n  ")}\n\nbody: #{response.body.to_s[0, 500]}"
  end
end
