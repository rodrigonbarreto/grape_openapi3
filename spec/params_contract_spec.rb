# frozen_string_literal: true

# End-to-end contract for parameters (values:, types:, JSON, headers) and the
# matching entity documentation keywords, generated from ContractApp::API.
RSpec.describe "Parameter contract (ContractApp::API)" do
  subject(:doc) { GrapeOpenapi3.generate(ContractApp::API, info: { title: "Contract", version: "v1" }) }

  let(:search) { doc.dig("paths", "/articles/search", "get") }

  def param(name)
    search["parameters"].find { |p| p["name"] == name } || raise("no parameter #{name}")
  end

  describe "values: on query params" do
    it "maps a bounded Range to minimum/maximum, never an exploded enum" do
      expect(param("limit")["schema"]).to eq("type" => "integer", "minimum" => 1, "maximum" => 100)
    end

    it "maps an endless Range to minimum only" do
      expect(param("min_score")["schema"]).to eq("type" => "number", "format" => "float", "minimum" => 0.5)
    end

    it "maps a beginless Range to maximum only" do
      expect(param("max_age")["schema"]).to eq("type" => "integer", "maximum" => 30)
    end

    it "unwraps the { value:, message: } form" do
      expect(param("page")["schema"]).to eq("type" => "integer", "minimum" => 1, "maximum" => 50)
    end

    it "drops a validator proc (arity 1) instead of leaking it into enum" do
      expect(param("code")["schema"]).to eq("type" => "string")
    end

    it "evaluates a lazy proc (arity 0) into an enum" do
      expect(param("sort")["schema"]).to eq("type" => "string", "enum" => %w[newest oldest])
    end

    it "puts enum on the items of an array param, not on the array" do
      expect(param("statuses")["schema"]).to eq(
        "type" => "array", "items" => { "type" => "string", "enum" => %w[draft published] },
      )
    end
  end

  describe "types: [A, B] (variant types)" do
    it "becomes oneOf" do
      expect(param("ref")["schema"]).to eq("oneOf" => [{ "type" => "integer" }, { "type" => "string" }])
    end
  end

  describe "desc headers:" do
    it "become header parameters with required and description" do
      expect(param("X-Tenant")).to eq(
        "name" => "X-Tenant", "in" => "header", "required" => true,
        "description" => "Tenant slug", "schema" => { "type" => "string" },
      )
      expect(param("X-Request-Id")).to include("in" => "header", "required" => false, "description" => "Trace id")
    end
  end

  describe "type: JSON in the request body" do
    subject(:props) do
      doc.dig("paths", "/articles/bulk", "post", "requestBody", "content", "application/json", "schema", "properties")
    end

    it "JSON accepts an object or an array of objects" do
      expect(props["payload"]).to eq(
        "oneOf"       => [{ "type" => "object" }, { "type" => "array", "items" => { "type" => "object" } }],
        "description" => "Single JSON object",
      )
    end

    it "Array[JSON] is an array of objects" do
      expect(props["items"]).to eq(
        "type" => "array", "items" => { "type" => "object" },
        "description" => "List of JSON objects", "nullable" => true,
      )
    end
  end

  describe "validator constraints on params" do
    it "regexp: becomes an ECMA-compatible pattern (\\A/\\z → ^/$)" do
      expect(param("slug")["schema"]).to eq("type" => "string", "pattern" => "^[a-z-]+$")
    end

    it "regexp: with { value:, message: } becomes a pattern" do
      expect(param("handle")["schema"]).to eq("type" => "string", "pattern" => "^@\\w+$")
    end

    it "length: { min:, max: } on a string becomes minLength/maxLength" do
      expect(param("name")["schema"]).to eq("type" => "string", "minLength" => 2, "maxLength" => 50)
    end

    it "length: { is: } pins minLength and maxLength" do
      expect(param("zip")["schema"]).to eq("type" => "string", "minLength" => 5, "maxLength" => 5)
    end

    it "length: on an array counts items; regexp: applies to each item" do
      expect(param("labels")["schema"]).to eq(
        "type" => "array", "maxItems" => 5, "items" => { "type" => "string", "pattern" => "^[a-z]+$" },
      )
    end

    it "allow_blank: false on a string becomes minLength: 1" do
      expect(param("q")["schema"]).to eq("type" => "string", "minLength" => 1)
    end

    it "reads keywords from the param's documentation: hash" do
      expect(param("pin")["schema"]).to eq("type" => "string", "minLength" => 4, "deprecated" => true)
    end

    it "reads validators of nested body params in a mounted API" do
      zip = doc.dig("paths", "/accounts", "post", "requestBody", "content", "application/json",
                    "schema", "properties", "address", "properties", "zip")
      expect(zip).to eq("type" => "string", "pattern" => "^\\d{5}$")
    end
  end

  describe "MetricEntity documentation" do
    subject(:props) { doc.dig("components", "schemas", "MetricEntity", "properties") }

    it "maps values: Range to minimum/maximum" do
      expect(props["priority"]).to eq("type" => "integer", "minimum" => 1, "maximum" => 5, "description" => "Priority")
    end

    it "maps an endless Range to minimum" do
      expect(props["ratio"]).to eq("type" => "number", "format" => "float", "minimum" => 0.0, "description" => "Ratio")
    end

    it "applies a Range on an array of scalars to its items" do
      expect(props["levels"]).to eq(
        "type" => "array", "items" => { "type" => "integer", "minimum" => 1, "maximum" => 3 }, "description" => "Levels",
      )
    end

    it "evaluates a lazy proc into an enum" do
      expect(props["kind"]).to eq("type" => "string", "enum" => %w[daily weekly], "description" => "Kind")
    end

    it "maps [A, B] to oneOf" do
      expect(props["reference"]).to eq(
        "oneOf" => [{ "type" => "integer" }, { "type" => "string" }], "description" => "Numeric id or slug",
      )
    end

    it "maps JSON to object-or-array-of-objects" do
      expect(props["payload"]).to eq(
        "oneOf"       => [{ "type" => "object" }, { "type" => "array", "items" => { "type" => "object" } }],
        "description" => "Arbitrary JSON",
      )
    end

    it "maps string keywords, converting a Ruby Regexp pattern" do
      expect(props["slug"]).to eq(
        "type" => "string", "minLength" => 3, "maxLength" => 40, "pattern" => "^[a-z0-9-]+$",
      )
    end

    it "puts item-count keywords on the array and string keywords on its items" do
      expect(props["labels"]).to eq(
        "type" => "array", "minItems" => 1, "maxItems" => 5, "uniqueItems" => true,
        "items" => { "type" => "string", "maxLength" => 20 },
      )
    end

    it "maps readOnly / writeOnly / deprecated" do
      expect(props["token"]).to eq("type" => "string", "readOnly" => true, "deprecated" => true)
      expect(props["secret"]).to eq("type" => "string", "writeOnly" => true)
    end

    it "accepts camelCase keys" do
      expect(props["step"]).to eq("type" => "number", "format" => "float", "multipleOf" => 0.5)
    end

    it "wraps a $ref in allOf to carry readOnly" do
      expect(props["tag"]).to eq("allOf" => [{ "$ref" => "#/components/schemas/TagEntity" }], "readOnly" => true)
    end
  end
end
