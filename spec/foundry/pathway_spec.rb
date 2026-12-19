# frozen_string_literal: true

require "open3"

# Pathway queries against the pathway fixture:
#
#   rails (medium):   linting -> routing -> layout      go (medium): go_linting
#                     linting -> assets  -> layout
#   behavioural:      session -> login   -> account
#                     session -> profile -> account
#   strains:          auth = session, login; full = all four behavioural traits
RSpec.describe "pathway queries" do
  root = FIXTURES.join("catalogues/pathway")

  around do |example|
    Dir.mktmpdir do |dir|
      @database = File.join(dir, "foundry.sqlite3")
      Foundry::Registration.register(root:, database: @database)
      example.run
    end
  end

  let(:catalogue) { Foundry::Catalogue.open(@database) }

  after { catalogue.close }

  def key_spec_traits(specs) = specs.map { |spec| spec["trait"] }

  describe "#upstream" do
    it "is transitive, excludes the trait, and collapses diamonds" do
      expect(catalogue.upstream("layout")).to eq(%w[assets linting routing])
      expect(catalogue.upstream("account")).to eq(%w[login profile session])
    end

    it "is empty for a root trait" do
      expect(catalogue.upstream("linting")).to eq([])
    end

    it "raises for an unknown trait" do
      expect { catalogue.upstream("nope") }.to raise_error(Foundry::Catalogue::NotFound, "unknown trait: nope")
    end
  end

  describe "#downstream" do
    it "is transitive, excludes the trait, and collapses diamonds" do
      expect(catalogue.downstream("linting")).to eq(%w[assets layout routing])
      expect(catalogue.downstream("session")).to eq(%w[account login profile])
      expect(catalogue.downstream("routing")).to eq(%w[layout])
    end

    it "is empty for a leaf trait" do
      expect(catalogue.downstream("layout")).to eq([])
    end

    it "raises for an unknown trait" do
      expect { catalogue.downstream("nope") }.to raise_error(Foundry::Catalogue::NotFound)
    end
  end

  describe "#specimen_traits" do
    it "is the strain's traits plus the medium's traits" do
      expect(catalogue.specimen_traits(strain: "auth", medium: "rails")).to eq(
        %w[assets layout linting login routing session]
      )
      expect(catalogue.specimen_traits(strain: "auth", medium: "go")).to eq(%w[go_linting login session])
    end

    it "raises for an unknown strain or medium" do
      expect { catalogue.specimen_traits(strain: "nope", medium: "rails") }
        .to raise_error(Foundry::Catalogue::NotFound, "unknown strain: nope")
      expect { catalogue.specimen_traits(strain: "auth", medium: "nope") }
        .to raise_error(Foundry::Catalogue::NotFound, "unknown medium: nope")
    end
  end

  describe "#required_key_specs" do
    it "is the key specs of every trait in scope that is neither the trait nor downstream of it" do
      specs = catalogue.required_key_specs("routing", strain: "auth", medium: "rails")
      # Not routing (itself), not layout (downstream); not go_linting (other
      # medium), not profile or account (other strain).
      expect(key_spec_traits(specs)).to eq(%w[assets linting login session])
      expect(specs.map { |spec| spec["path"] }).to all(end_with("/key_check.rb"))
      expect(specs.map { |spec| spec["key"] }).to all(eq(1))
    end

    it "includes upstream traits and traits outside the pathway" do
      specs = catalogue.required_key_specs("login", strain: "full", medium: "rails")
      expect(key_spec_traits(specs)).to eq(%w[assets layout linting profile routing session])
    end

    it "excludes everything downstream of a root trait" do
      specs = catalogue.required_key_specs("linting", strain: "auth", medium: "rails")
      expect(key_spec_traits(specs)).to eq(%w[login session])
    end

    it "uses the other medium's traits in that medium" do
      specs = catalogue.required_key_specs("session", strain: "full", medium: "go")
      expect(key_spec_traits(specs)).to eq(%w[go_linting])
    end

    it "raises when the trait is not in the specimen's scope" do
      expect { catalogue.required_key_specs("go_linting", strain: "auth", medium: "rails") }
        .to raise_error(Foundry::Catalogue::OutOfScope, /go_linting is not in scope/)
      expect { catalogue.required_key_specs("account", strain: "auth", medium: "rails") }
        .to raise_error(Foundry::Catalogue::OutOfScope)
    end

    it "raises NotFound, not OutOfScope, for an unknown trait" do
      expect { catalogue.required_key_specs("nope", strain: "auth", medium: "rails") }
        .to raise_error(Foundry::Catalogue::NotFound, "unknown trait: nope")
      expect { catalogue.required_key_specs_within("nope", %w[session]) }
        .to raise_error(Foundry::Catalogue::NotFound, "unknown trait: nope")
    end
  end

  describe "#required_key_specs_within" do
    it "takes an explicit scope" do
      specs = catalogue.required_key_specs_within("assets", %w[linting assets routing layout])
      expect(key_spec_traits(specs)).to eq(%w[linting routing])
    end

    it "is empty when the trait is the whole scope" do
      expect(catalogue.required_key_specs_within("session", %w[session])).to eq([])
    end

    it "raises for an unknown trait in scope, or a trait outside it" do
      expect { catalogue.required_key_specs_within("session", %w[session nope]) }
        .to raise_error(Foundry::Catalogue::NotFound, "unknown trait: nope")
      expect { catalogue.required_key_specs_within("login", %w[session]) }
        .to raise_error(Foundry::Catalogue::OutOfScope)
    end
  end

  describe "Foundry.absolute_path" do
    it "resolves a catalogue path against a root, foundry's by default" do
      path = catalogue.key_spec("login")["path"]
      expect(Foundry.absolute_path(path, root:)).to eq(root.join("traits/login/key_check.rb").to_s)
      expect(File).to exist(Foundry.absolute_path(path, root:))
      expect(Foundry.absolute_path("traits/x.rb")).to eq(FOUNDRY_ROOT.join("traits/x.rb").to_s)
    end
  end

  describe "bin/pathway" do
    def pathway(*args)
      Open3.capture3(FOUNDRY_ROOT.join("bin/pathway").to_s, *args, "--database", @database)
    end

    it "prints upstream and downstream traits, one per line" do
      expect(pathway("upstream", "layout")).to match([eq("assets\nlinting\nrouting\n"), "", be_success])
      expect(pathway("downstream", "session")).to match([eq("account\nlogin\nprofile\n"), "", be_success])
    end

    it "prints the key spec paths a mutant must pass, relative or absolute" do
      out, _, status = pathway("key-specs", "routing", "--strain", "auth", "--medium", "rails")
      expect(status).to be_success
      expect(out.lines(chomp: true)).to eq(%w[assets linting login session].map { |t| "traits/#{t}/key_check.rb" })

      out, = pathway("key-specs", "assets", "--traits", "linting,assets,layout", "--absolute", "--root", root.to_s)
      expect(out).to eq("#{root.join("traits/linting/key_check.rb")}\n")
    end

    it "fails on an unknown trait or a missing scope" do
      _, err, status = pathway("upstream", "nope")
      expect([err, status.exitstatus]).to eq(["unknown trait: nope\n", 1])
      _, err, status = pathway("key-specs", "routing")
      expect(err).to include("needs --strain and --medium")
      expect(status.exitstatus).to eq(2)
    end
  end
end
