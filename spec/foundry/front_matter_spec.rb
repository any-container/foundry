# frozen_string_literal: true

RSpec.describe Foundry::FrontMatter do
  describe ".parse" do
    it "reads YAML between the opening and closing --- lines" do
      expect(described_class.parse("---\ntype: Trait\ntags: [a]\n---\n\n# Body\n")).to eq("type" => "Trait", "tags" => ["a"])
    end

    it "reads CRLF line endings" do
      expect(described_class.parse("---\r\ntype: Trait\r\n---\r\n# Body\r\n")).to eq("type" => "Trait")
    end

    it "reads front matter that ends the file" do
      expect(described_class.parse("---\ntype: Trait\n---")).to eq("type" => "Trait")
    end

    it "permits dates and times" do
      data = described_class.parse("---\ndate: 2026-11-05\nat: 2026-11-05T00:00:00Z\n---\n")
      expect(data).to include("date" => Date.new(2026, 11, 5), "at" => Time.utc(2026, 11, 5))
    end

    it "returns nil without a closing ---" do
      expect(described_class.parse("---\ntype: Trait\n# Body\n")).to be_nil
    end

    it "returns nil when the file does not start with ---" do
      expect(described_class.parse("# Title\n---\ntype: Trait\n---\n")).to be_nil
    end

    it "returns nil when the YAML is not a mapping" do
      expect(described_class.parse("---\n- a\n---\n")).to be_nil
    end

    it "refuses unsafe YAML" do
      expect { described_class.parse("---\nx: !ruby/object:Object {}\n---\n") }.to raise_error(Psych::DisallowedClass)
    end
  end
end
