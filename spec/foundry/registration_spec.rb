# frozen_string_literal: true

require "fileutils"

RSpec.describe Foundry::Registration do
  catalogues = FIXTURES.join("catalogues")

  def errors_for(root)
    described_class.new(root).errors
  end

  # Copies the valid fixture to a temp dir, lets the example change it, and
  # returns the registration errors.
  def errors_after
    Dir.mktmpdir do |dir|
      FileUtils.cp_r("#{FIXTURES.join("catalogues/valid")}/.", dir)
      yield Pathname(dir)
      errors_for(dir)
    end
  end

  def edit(path)
    path.write(yield(path.read))
  end

  describe "the valid fixture" do
    around do |example|
      Dir.mktmpdir { |dir| @dir = Pathname(dir); example.run }
    end

    let(:database) { @dir.join("foundry.sqlite3") }
    let(:catalogue) { Foundry::Catalogue.open(database) }

    before { described_class.register(root: catalogues.join("valid"), database:) }
    after { catalogue.close }

    it "registers media, traits with their kind, and strains" do
      expect(catalogue.media.map { |m| m["name"] }).to eq(%w[go rails])
      expect(catalogue.traits.to_h { |t| [t["name"], [t["kind"], t["medium"]]] }).to eq(
        "go_linting" => %w[medium go], "linting" => %w[medium rails], "login" => ["behavioural", nil],
        "routing" => %w[medium rails], "session" => ["behavioural", nil]
      )
      expect(catalogue.strains.map { |s| s["name"] }).to eq(%w[auth bare])
      expect(catalogue.strain_traits("auth")).to eq(%w[login session])
      expect(catalogue.strain_traits("bare")).to eq([])
    end

    it "registers pathway edges" do
      expect(catalogue.parents("routing")).to eq(%w[linting])
      expect(catalogue.parents("login")).to eq(%w[session])
      expect(catalogue.parents("session")).to eq([])
    end

    it "registers each trait's key spec, with its path from the catalogue root" do
      expect(catalogue.key_spec("login")).to include("path" => "traits/login/key_check.rb", "key" => 1, "security" => 0)
    end

    it "replaces an existing database" do
      described_class.register(root: catalogues.join("valid"), database:)
      expect(catalogue.traits.size).to eq(5)
    end
  end

  it "writes nothing when the catalogue is invalid" do
    Dir.mktmpdir do |dir|
      database = File.join(dir, "foundry.sqlite3")
      expect { described_class.register(root: catalogues.join("incomplete_strain"), database:) }
        .to raise_error(described_class::Invalid, /complete strain/)
      expect(Dir.children(dir)).to be_empty
    end
  end

  describe "rules from CONTEXT.md" do
    it "rejects a strain missing a trait upstream of its members (complete strain)" do
      expect(errors_for(catalogues.join("incomplete_strain"))).to eq(
        ["strains/auth/STRAIN.md: missing upstream traits session (complete strain)"]
      )
    end

    it "rejects a behavioural trait with a medium trait as a parent (portable strain)" do
      expect(errors_for(catalogues.join("unportable_trait"))).to eq(
        ["traits/session/TRAIT.md: behavioural trait has medium trait linting as a parent (portable strain)"]
      )
    end

    it "rejects a medium trait with a parent in another medium (medium pathway)" do
      expect(errors_for(catalogues.join("cross_medium_parent"))).to eq(
        ["traits/routing/TRAIT.md: medium trait in rails has parent go_linting outside that medium (medium pathway)"]
      )
    end

    it "rejects a medium trait in a strain (portable strain)" do
      errors = errors_after { |dir| edit(dir.join("strains/bare/STRAIN.md")) { |s| s.sub("traits: []", "traits: [linting]") } }
      expect(errors).to eq(["strains/bare/STRAIN.md: medium trait linting cannot be in a strain (portable strain)"])
    end

    it "rejects a medium trait with a behavioural parent (medium pathway)" do
      errors = errors_after { |dir| edit(dir.join("traits/linting/TRAIT.md")) { |s| s.sub("parents: []", "parents: [session]") } }
      expect(errors).to eq(["traits/linting/TRAIT.md: medium trait in rails has parent session outside that medium (medium pathway)"])
    end
  end

  describe "other checks" do
    it "accepts the valid fixture" do
      expect(errors_for(catalogues.join("valid"))).to be_empty
    end

    it "rejects a parent that is not registered" do
      errors = errors_after { |dir| edit(dir.join("traits/login/TRAIT.md")) { |s| s.sub("[session]", "[session, profile]") } }
      expect(errors).to eq(["traits/login/TRAIT.md: parent profile is not a registered trait"])
    end

    it "rejects a pathway cycle" do
      errors = errors_after { |dir| edit(dir.join("traits/session/TRAIT.md")) { |s| s.sub("parents: []", "parents: [login]") } }
      expect(errors).to contain_exactly(
        "traits/login/TRAIT.md: is its own ancestor (pathway cycle)",
        "traits/session/TRAIT.md: is its own ancestor (pathway cycle)"
      )
    end

    it "rejects a trait without exactly one key spec" do
      errors = errors_after do |dir|
        edit(dir.join("traits/login/TRAIT.md")) { |s| s.sub("key: true", "key: false") }
        dir.join("traits/session/other_check.rb").write("# other check\n")
        edit(dir.join("traits/session/TRAIT.md")) { |s| s.sub("specs:\n", "specs:\n  - { path: other_check.rb, key: true }\n") }
      end
      expect(errors).to contain_exactly(
        "traits/login/TRAIT.md: must have exactly one key spec, has 0",
        "traits/session/TRAIT.md: must have exactly one key spec, has 2"
      )
    end

    it "rejects a spec file that does not exist" do
      errors = errors_after { |dir| dir.join("traits/login/key_check.rb").delete }
      expect(errors).to eq(['traits/login/TRAIT.md: spec "key_check.rb" does not exist'])
    end

    it "rejects an unknown kind and an unknown medium" do
      errors = errors_after do |dir|
        edit(dir.join("traits/login/TRAIT.md")) { |s| s.sub("kind: behavioural", "kind: other") }
        edit(dir.join("traits/go_linting/TRAIT.md")) { |s| s.sub("medium: go", "medium: rust") }
      end
      expect(errors).to contain_exactly(
        "traits/login/TRAIT.md: kind must be one of behavioural, medium",
        'traits/go_linting/TRAIT.md: unknown medium "rust"'
      )
    end

    it "rejects a behavioural trait with a medium" do
      errors = errors_after { |dir| edit(dir.join("traits/session/TRAIT.md")) { |s| s.sub("kind: behavioural", "kind: behavioural\nmedium: rails") } }
      expect(errors).to eq(["traits/session/TRAIT.md: a behavioural trait has no medium"])
    end

    it "rejects duplicate parents, strain members and specs" do
      errors = errors_after do |dir|
        edit(dir.join("traits/login/TRAIT.md")) { |s| s.sub("[session]", "[session, session]") }
        edit(dir.join("strains/auth/STRAIN.md")) { |s| s.sub("traits: [", "traits: [login, ") }
        edit(dir.join("traits/session/TRAIT.md")) { |s| s.sub("specs:\n", "specs:\n  - { path: ./key_check.rb }\n") }
      end
      expect(errors).to contain_exactly(
        "traits/login/TRAIT.md: parents lists session more than once",
        "strains/auth/STRAIN.md: traits lists login more than once",
        "traits/session/TRAIT.md: specs list traits/session/key_check.rb more than once"
      )
    end

    it "rejects a spec outside its trait's folder" do
      errors = errors_after { |dir| edit(dir.join("traits/login/TRAIT.md")) { |s| s.sub("path: key_check.rb", "path: ../session/key_check.rb") } }
      expect(errors).to eq(['traits/login/TRAIT.md: spec "../session/key_check.rb" must be inside traits/login/'])
    end

    it "rejects a strain member that is not registered" do
      errors = errors_after { |dir| edit(dir.join("strains/bare/STRAIN.md")) { |s| s.sub("traits: []", "traits: [profile]") } }
      expect(errors).to eq(["strains/bare/STRAIN.md: trait profile is not a registered trait"])
    end

    it "rejects a document whose name or type does not match its folder" do
      errors = errors_after do |dir|
        edit(dir.join("media/go/MEDIUM.md")) { |s| s.sub("medium: go", "medium: golang") }
        edit(dir.join("strains/auth/STRAIN.md")) { |s| s.sub("type: Strain", "type: Trait") }
      end
      expect(errors).to include(
        "media/go/MEDIUM.md: medium must equal the folder name, go",
        "strains/auth/STRAIN.md: type must be Strain"
      )
    end

    it "rejects a folder without its document" do
      errors = errors_after { |dir| dir.join("strains/bare/STRAIN.md").delete }
      expect(errors).to eq(["strains/bare: missing STRAIN.md"])
    end
  end
end
