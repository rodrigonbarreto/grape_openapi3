# frozen_string_literal: true

require "bigdecimal"

RSpec.describe GrapeOpenapi3::ValuesMapper do
  def map(values)
    described_class.call(values)
  end

  it { expect(map(nil)).to eq({}) }
  it { expect(map(%w[a b])).to eq("enum" => %w[a b]) }
  it { expect(map(:only)).to eq("enum" => [:only]) }

  describe "ranges" do
    it { expect(map(1..10)).to eq("minimum" => 1, "maximum" => 10) }
    it { expect(map(1...10)).to eq("minimum" => 1, "maximum" => 10, "exclusiveMaximum" => true) }
    it { expect(map(0.5..)).to eq("minimum" => 0.5) }
    it { expect(map(..30)).to eq("maximum" => 30) }
    it { expect(map(("a".."c"))).to eq("enum" => %w[a b c]) }
    it { expect(map(("a"..))).to eq({}) }

    # BigDecimal serializes to a JSON *string* ("0.0"), which would make the
    # keyword invalid — bounds are normalized to Integer/Float.
    it "normalizes BigDecimal bounds to JSON numbers" do
      result = map(BigDecimal("0")..BigDecimal("9.99"))
      expect(result).to eq("minimum" => 0, "maximum" => 9.99)
      expect(JSON.generate(result)).to eq('{"minimum":0,"maximum":9.99}')
    end

    it "normalizes BigDecimal enum values" do
      expect(JSON.generate(map([BigDecimal("1.5"), BigDecimal("2")]))).to eq('{"enum":[1.5,2]}')
    end

    it "never expands a large numeric range" do
      expect(map(1..1_000_000)).to eq("minimum" => 1, "maximum" => 1_000_000)
    end
  end

  describe "procs" do
    it "evaluates a zero-arity proc" do
      expect(map(-> { 1..5 })).to eq("minimum" => 1, "maximum" => 5)
    end

    it "ignores a validator proc" do
      expect(map(->(v) { v.positive? })).to eq({})
    end

    it "ignores a lazy proc that raises (e.g. no DB at doc-generation time)" do
      expect(map(-> { raise "no database" })).to eq({})
    end
  end

  it "unwraps { value:, message: }" do
    expect(map({ value: %w[x y], message: "bad" })).to eq("enum" => %w[x y])
  end
end
