# frozen_string_literal: true

# End-to-end contract for the `responses` of every operation and for the
# entity schemas they reference, generated from ContractApp::API.
RSpec.describe "Response contract (ContractApp::API)" do
  subject(:doc) do
    GrapeOpenapi3.generate(
      ContractApp::API,
      info:             { title: "Contract", version: "v1" },
      security_schemes: { "Bearer" => { type: "http", scheme: "bearer" } },
      security:         [{ "Bearer" => [] }],
    )
  end

  def op(method, path)
    doc.dig("paths", path, method)
  end

  def responses(method, path)
    op(method, path)["responses"]
  end

  def json_schema(response)
    response.dig("content", "application/json", "schema")
  end

  def ref(name)
    { "$ref" => "#/components/schemas/#{name}" }
  end

  describe "status codes per operation" do
    {
      ["get",    "/articles"]                => %w[200 401],
      ["post",   "/articles"]                => %w[201 422 409 400 401],
      ["post",   "/articles/import"]         => %w[200 202 401],
      ["get",    "/articles/search"]         => %w[200 401],
      ["post",   "/articles/bulk"]           => %w[202 401],
      ["get",    "/articles/{id}"]           => %w[200 404 401],
      ["put",    "/articles/{id}"]           => %w[200 401],
      ["patch",  "/articles/{id}"]           => %w[200 401],
      ["delete", "/articles/{id}"]           => %w[204 401],
      ["delete", "/articles/{id}/archive"]   => %w[200 401],
      ["post",   "/articles/{id}/publish"]   => %w[201 401],
    }.each do |(method, path), codes|
      it "#{method.upcase} #{path} → #{codes.join(', ')}" do
        expect(responses(method, path).keys).to match_array(codes)
      end
    end
  end

  describe "success bodies" do
    it "array success wraps the entity $ref in an array" do
      expect(json_schema(responses("get", "/articles")["200"]))
        .to eq("type" => "array", "items" => ref("ArticleEntity"))
    end

    it "single success references the entity" do
      expect(json_schema(responses("get", "/articles/{id}")["200"])).to eq(ref("ArticleEntity"))
    end

    it "POST success defaults to 201 with the entity body" do
      expect(json_schema(responses("post", "/articles")["201"])).to eq(ref("ArticleEntity"))
    end

    it "DELETE with an explicit success model keeps 200 and its body" do
      expect(json_schema(responses("delete", "/articles/{id}/archive")["200"])).to eq(ref("ArticleEntity"))
    end

    it "DELETE without a success entity is 204 with no body" do
      expect(responses("delete", "/articles/{id}")["204"]).to eq("description" => "No Content")
    end
  end

  describe "multiple success responses (success: [...])" do
    subject(:resps) { responses("post", "/articles/import") }

    it "documents each success code with its own body and message" do
      expect(resps["200"]).to eq(
        "description" => "Imported synchronously",
        "content"     => { "application/json" => { "schema" => ref("ArticleEntity") } },
      )
      expect(resps["202"]).to eq("description" => "Import queued")
    end
  end

  describe "failure bodies and descriptions" do
    subject(:resps) { responses("post", "/articles") }

    it "typed failure references its error entity" do
      expect(resps["422"]).to eq(
        "description" => "Validation failed",
        "content"     => { "application/json" => { "schema" => ref("ErrorEntity") } },
      )
    end

    it "array-form failure without a message falls back to the HTTP reason phrase" do
      expect(resps["409"]).to eq("description" => "Conflict")
    end

    it "hash-form failure without a message falls back to the HTTP reason phrase" do
      expect(resps["400"]).to eq("description" => "Bad Request")
    end

    it "adds 401 automatically under global security" do
      expect(resps["401"]).to eq("description" => "Unauthorized")
    end
  end

  describe "operationIds" do
    it "are unique across the document" do
      ids = doc["paths"].values.flat_map { |item| item.values.map { |o| o["operationId"] } }
      expect(ids).to eq(ids.uniq)
    end

    it "keeps update* for PUT and gives PATCH on the same path its own id" do
      expect(op("put",   "/articles/{id}")["operationId"]).to eq("updateArticle")
      expect(op("patch", "/articles/{id}")["operationId"]).to eq("patchArticle")
    end

    it "honours an explicit nickname" do
      expect(op("post", "/articles/{id}/publish")["operationId"]).to eq("publishArticleNow")
    end
  end

  describe "ArticleEntity schema" do
    subject(:schema) { doc.dig("components", "schemas", "ArticleEntity") }

    let(:props) { schema["properties"] }

    it "includes inherited exposures" do
      expect(props["id"]).to include("type" => "integer")
      expect(schema["required"]).to include("id")
    end

    it "renders a block exposure as an inline object with its own required list" do
      expect(props["stats"]).to eq(
        "type"        => "object",
        "description" => "Engagement stats",
        "properties"  => {
          "views"     => { "type" => "integer", "description" => "View count" },
          "rating"    => { "type" => "number", "format" => "float", "description" => "Average rating" },
          "breakdown" => {
            "type"        => "object",
            "description" => "Per-channel breakdown",
            "properties"  => { "web" => { "type" => "integer" }, "mobile" => { "type" => "integer" } },
            "required"    => ["web"],
          },
        },
        "required"    => ["views"],
      )
      expect(schema["required"]).to include("stats")
    end

    it "flattens merge: true entity exposures into the parent" do
      expect(props).not_to have_key("audit")
      expect(props["created_by"]).to eq("type" => "string", "description" => "Author")
      expect(props["created_at"]).to eq("type" => "string", "format" => "date-time", "description" => "Creation time")
      expect(schema["required"]).to include("created_by", "created_at")
    end

    it "does not emit a component for an entity that is only merged" do
      expect(doc.dig("components", "schemas")).not_to have_key("AuditEntity")
    end

    it "flattens merge: true block exposures into the parent" do
      expect(props).not_to have_key("flags")
      expect(props["pinned"]).to eq("type" => "boolean", "description" => "Pinned to top")
      expect(schema["required"]).to include("pinned")
    end

    it "never marks a conditional exposure as required" do
      expect(props).to have_key("internal_notes")
      expect(schema["required"]).not_to include("internal_notes")
    end

    it "has exactly the expected required list" do
      expect(schema["required"]).to match_array(%w[id title stats created_by created_at pinned tags])
    end
  end
end
