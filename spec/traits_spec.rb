# frozen_string_literal: true

require "date"
require "yaml"

# Checks the trait layout rules in traits/CONTEXT.md.
RSpec.describe "traits/" do
  front_matter = lambda do |path|
    match = File.read(path).match(/\A---\n(.*?)\n---\n/m)
    match && YAML.safe_load(match[1], permitted_classes: [Date, Time])
  end

  trait_dirs = FOUNDRY_ROOT.glob("traits/*/").sort

  it "has at least one trait" do
    expect(trait_dirs).not_to be_empty
  end

  trait_dirs.each do |dir|
    name = dir.basename.to_s

    describe "#{name}/" do
      it "has a snake case name" do
        expect(name).to match(/\A[a-z][a-z0-9]*(_[a-z0-9]+)*\z/)
      end

      it "registers through TRAIT.md front matter with type: Trait and trait: #{name}" do
        data = front_matter.call(dir.join("TRAIT.md"))

        expect(data).to include("type" => "Trait", "trait" => name)
        expect(data["title"]).to be_a(String).and(satisfy { |title| !title.strip.empty? })
      end

      it "has a template.rb" do
        expect(dir.join("template.rb")).to be_file
      end

      it "has no payload Markdown file that registers with type: Trait" do
        registering = dir.glob("*/**/*.md").select do |path|
          data = front_matter.call(path)
          data.is_a?(Hash) && data["type"] == "Trait"
        end

        expect(registering).to be_empty
      end

      dir.glob("*/TRAIT.md").each do |stack_trait|
        stack = stack_trait.dirname.basename

        it "has no front matter in #{stack}/TRAIT.md, which must not register" do
          expect(front_matter.call(stack_trait)).to be_nil
        end
      end
    end
  end
end
