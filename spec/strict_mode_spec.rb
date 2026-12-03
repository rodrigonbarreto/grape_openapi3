# frozen_string_literal: true

RSpec.describe "Strict mode" do
  let(:info) { { title: "Strict", version: "v1" } }

  def generate(app, **opts)
    GrapeOpenapi3.generate(app, info: info, **opts)
  end

  let(:expected_issues) do
    [
      "GapEntity.untyped: no documentation type — documented as string",
      "GapEntity.no_type: no documentation type — documented as string",
      "GapEntity.amount: unknown type StrictEntities::Money — documented as string",
      "GapEntity.label: unknown type Labelish — documented as string",
      "GapEntity.list: unknown type StrictEntities::Money — documented as string",
      "GapEntity.owner: using: StrictEntities::DoesNotExist cannot be resolved — documented as object",
      "GapEntity.meta.source: no documentation type — documented as string",
      "GET /gaps/{id}: param id has no type — documented as string",
      "GET /gaps/plain: 200 response has no schema",
      "POST /gaps: param name has no type — documented as string",
      "POST /gaps: param address[street] has no type — documented as string",
    ]
  end

  describe "strict: true" do
    it "raises StrictModeError listing every gap" do
      expect { generate(StrictApp::API, strict: true) }.to raise_error(GrapeOpenapi3::StrictModeError) { |error|
        expect(error.issues).to match_array(expected_issues)
        expected_issues.each { |issue| expect(error.message).to include(issue) }
      }
    end

    it "does not report fully documented APIs" do
      expect { generate(ContractApp::API, strict: true) }.not_to raise_error
    end
  end

  describe "strict: :warn" do
    it "warns once per gap and still returns the document" do
      doc = nil
      expect { doc = generate(StrictApp::API, strict: :warn) }
        .to output(/\[grape_openapi3\] GapEntity\.untyped: no documentation type/).to_stderr
      expect(doc["paths"]).to have_key("/gaps/{id}")
    end
  end

  describe "default (strict: false)" do
    it "reports nothing and produces the same document" do
      expect { generate(StrictApp::API) }.not_to output.to_stderr
    end

    it "documents an unresolvable using: as a plain object instead of a broken $ref" do
      owner = generate(StrictApp::API).dig("components", "schemas", "GapEntity", "properties", "owner")
      expect(owner).to eq("type" => "object")
    end

    it "keeps the document valid despite the gaps" do
      expect(OpenapiValidation.errors(generate(StrictApp::API))).to eq([])
    end
  end

  it "rejects an unknown strict value" do
    expect { generate(StrictApp::API, strict: :loud) }.to raise_error(ArgumentError, /strict/)
  end
end
