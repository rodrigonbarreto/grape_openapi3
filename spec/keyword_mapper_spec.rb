# frozen_string_literal: true

RSpec.describe GrapeOpenapi3::KeywordMapper do
  describe ".call" do
    it "splits keywords into value-schema and property-level groups" do
      scalar, own = described_class.call(min_length: 2, max_items: 3, read_only: true)
      expect(scalar).to eq("minLength" => 2)
      expect(own).to eq("maxItems" => 3, "readOnly" => true)
    end

    it "accepts camelCase and string keys" do
      scalar, own = described_class.call("maxLength" => 9, uniqueItems: true)
      expect(scalar).to eq("maxLength" => 9)
      expect(own).to eq("uniqueItems" => true)
    end

    it "keeps false values (deprecated: false is meaningful)" do
      expect(described_class.call(deprecated: false).last).to eq("deprecated" => false)
    end

    it "ignores unknown keys and nil" do
      expect(described_class.call(type: String, desc: "x")).to eq([{}, {}])
      expect(described_class.call(nil)).to eq([{}, {}])
    end
  end

  describe ".pattern" do
    it { expect(described_class.pattern(/\A\d+\z/)).to eq("^\\d+$") }
    it { expect(described_class.pattern(/\A\w+\Z/)).to eq("^\\w+$") }
    it { expect(described_class.pattern("^[a-z]+$")).to eq("^[a-z]+$") }
    it { expect(described_class.pattern({ value: /^x$/, message: "m" })).to eq("^x$") }
    it { expect(described_class.pattern(nil)).to be_nil }

    it "skips extended-mode regexps (whitespace/comments are not ECMA)" do
      expect(described_class.pattern(/ \d+ # digits /x)).to be_nil
    end
  end
end
