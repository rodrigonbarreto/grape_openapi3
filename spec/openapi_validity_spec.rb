# frozen_string_literal: true

require_relative "../example/document"

# Every document the gem generates must be a valid OpenAPI 3.0 document —
# meta-schema, unique operationIds, resolvable $refs, sane responses.
RSpec.describe "Generated OpenAPI documents" do
  let(:info) { { title: "Test", version: "v1" } }
  let(:bearer) do
    { security_schemes: { "Bearer" => { type: "http", scheme: "bearer" } }, security: [{ "Bearer" => [] }] }
  end

  shared_examples "a valid OpenAPI 3.0 document" do
    it "has no validation errors" do
      expect(OpenapiValidation.errors(doc)).to eq([])
    end
  end

  describe "TestApp::API" do
    subject(:doc) { GrapeOpenapi3.generate(TestApp::API, info: info) }

    it_behaves_like "a valid OpenAPI 3.0 document"
  end

  describe "TestApp::API with global security" do
    subject(:doc) { GrapeOpenapi3.generate(TestApp::API, info: info, **bearer) }

    it_behaves_like "a valid OpenAPI 3.0 document"
  end

  describe "ContractApp::API" do
    subject(:doc) { GrapeOpenapi3.generate(ContractApp::API, info: info, **bearer) }

    it_behaves_like "a valid OpenAPI 3.0 document"
  end

  describe "example ProductsAPI" do
    subject(:doc) { ProductsAPI.openapi_document }

    it_behaves_like "a valid OpenAPI 3.0 document"

    it "has no documentation gaps (strict mode)" do
      expect { GrapeOpenapi3.generate(ProductsAPI::API, info: { title: "x", version: "1" }, strict: true) }
        .not_to raise_error
    end

    # Snapshot: any change in generator output shows up as a diff in example/openapi.json.
    # Regenerate with: bundle exec ruby example/generate.rb
    it "matches the committed example/openapi.json" do
      committed = JSON.parse(File.read(File.expand_path("../example/openapi.json", __dir__)))
      expect(JSON.parse(JSON.generate(doc))).to eq(committed),
        "example/openapi.json is stale — run `bundle exec ruby example/generate.rb` and review the diff"
    end
  end

  describe "the validator itself" do
    it "catches a broken document" do
      broken = {
        "openapi" => "3.0.0",
        "info"    => { "title" => "x", "version" => "1" },
        "paths"   => {
          "/a"     => { "get" => { "operationId" => "dup", "responses" => { "404" => { "description" => "" } } } },
          "/b/{id}" => { "get" => { "operationId" => "dup",
                                    "responses"   => { "200" => { "description" => "ok",
                                                                  "content" => { "application/json" => { "schema" => { "$ref" => "#/components/schemas/Nope" } } } } } } },
        },
      }

      expect(OpenapiValidation.errors(broken)).to include(
        a_string_matching(/operationId "dup" used 2 times/),
        a_string_matching(%r{unresolved \$ref: #/components/schemas/Nope}),
        a_string_matching(%r{GET /a: no 2xx response}),
        a_string_matching(%r{GET /a 404: empty description}),
        a_string_matching(%r{GET /b/\{id\}: path params}),
      )
    end
  end
end
