# frozen_string_literal: true

require "fileutils"
require "pathname"

module Foundry
  # Reads media, traits and strains from front matter under a catalogue root,
  # validates them, and writes the catalogue database.
  #
  #   media/<name>/MEDIUM.md     type: Medium, medium: <name>
  #   traits/<name>/TRAIT.md     type: Trait,  trait: <name>, kind, medium, parents, specs
  #   strains/<name>/STRAIN.md   type: Strain, strain: <name>, traits
  #
  # Validation collects every error and raises Invalid with all of them, so
  # one run reports everything wrong with a PR. Nothing is written unless the
  # whole catalogue is valid.
  class Registration
    KINDS = %w[behavioural medium].freeze
    NAME = /\A[a-z][a-z0-9]*(_[a-z0-9]+)*\z/

    class Invalid < StandardError
      attr_reader :errors

      def initialize(errors)
        @errors = errors
        super("catalogue is invalid:\n#{errors.map { |error| "  - #{error}" }.join("\n")}")
      end
    end

    Medium = Struct.new(:name, :title, :description, :path, keyword_init: true)
    Trait = Struct.new(:name, :kind, :medium, :title, :description, :path, :parents, :specs, keyword_init: true) do
      def medium? = kind == "medium"
      def behavioural? = kind == "behavioural"
    end
    Spec = Struct.new(:path, :key, :security, keyword_init: true)
    Strain = Struct.new(:name, :title, :description, :path, :traits, keyword_init: true)

    def self.register(root: ROOT, database: DEFAULT_DATABASE)
      new(root).register(database)
    end

    attr_reader :root, :errors, :media, :traits, :strains

    def initialize(root = ROOT)
      @root = Pathname(root)
      @errors = []
      @media = {}
      @traits = {}
      @strains = {}
      load_media
      load_traits
      load_strains
      validate
    end

    def valid? = errors.empty?

    # Writes the catalogue to `database`, replacing it. Builds a temporary file
    # first and renames it into place, so a failed run leaves the old one.
    def register(database)
      raise Invalid, errors unless valid?

      database = Pathname(database)
      FileUtils.mkdir_p(database.dirname)
      tmp = database.sub_ext(".tmp#{database.extname}")
      FileUtils.rm_f(tmp)
      catalogue = Catalogue.create(tmp)
      begin
        catalogue.db.transaction { write(catalogue.db) }
      ensure
        catalogue.close
      end
      File.rename(tmp, database)
      { media: media.size, traits: traits.size, strains: strains.size }
    ensure
      FileUtils.rm_f(tmp) if tmp
    end

    # Every trait upstream of `name` (its parents, their parents, ...), from
    # the loaded front matter. Used for strain completeness at registration;
    # step 3 queries the database instead.
    def upstream_of(name, seen = Set.new)
      (traits[name]&.parents || []).each do |parent|
        next if seen.include?(parent)

        seen << parent
        upstream_of(parent, seen)
      end
      seen
    end

    private

    def documents(folder, file)
      root.glob("#{folder}/*/").sort.map { |dir| [dir.basename.to_s, dir.join(file)] }
    end

    def relative(path) = path.relative_path_from(root).to_s

    def error(path, message)
      errors << "#{relative(path)}: #{message}"
    end

    # Reads front matter and checks the keys every document has. Returns nil
    # (after recording errors) when the document can't be registered at all.
    def front_matter(name, path, type, key)
      unless path.file?
        error(path.dirname, "missing #{path.basename}")
        return nil
      end
      data = FrontMatter.read(path)
      if data.nil?
        error(path, "has no front matter")
        return nil
      end
      error(path, "type must be #{type}") unless data["type"] == type
      error(path, "#{key} must equal the folder name, #{name}") unless data[key] == name
      error(path, "folder name #{name} must be snake case") unless NAME.match?(name)
      error(path, "title is required") unless data["title"].is_a?(String) && !data["title"].strip.empty?
      data
    rescue Psych::Exception => e
      error(path, "invalid YAML front matter: #{e.message}")
      nil
    end

    def names(data, path, key)
      value = data.fetch(key, [])
      unless value.is_a?(Array) && value.all?(String)
        error(path, "#{key} must be a list of names")
        return []
      end
      duplicates = value.tally.select { |_, count| count > 1 }.keys
      error(path, "#{key} lists #{duplicates.join(", ")} more than once") unless duplicates.empty?
      value.uniq
    end

    def load_media
      documents("media", "MEDIUM.md").each do |name, path|
        data = front_matter(name, path, "Medium", "medium") or next
        media[name] = Medium.new(name:, title: data["title"], description: data["description"], path: relative(path))
      end
    end

    def load_traits
      documents("traits", "TRAIT.md").each do |name, path|
        data = front_matter(name, path, "Trait", "trait") or next
        kind = data["kind"]
        error(path, "kind must be one of #{KINDS.join(", ")}") unless KINDS.include?(kind)
        traits[name] = Trait.new(
          name:, kind:, medium: data["medium"], title: data["title"], description: data["description"],
          path: relative(path), parents: names(data, path, "parents"), specs: load_specs(data, path)
        )
      end
    end

    def load_specs(data, path)
      entries = data.fetch("specs", [])
      unless entries.is_a?(Array) && entries.all?(Hash)
        error(path, "specs must be a list of { path, key, security }")
        return []
      end
      specs = entries.map do |entry|
        spec_path = path.dirname.join(entry["path"].to_s).cleanpath
        if !spec_path.to_s.start_with?("#{path.dirname}/")
          # Keeps spec paths unique across traits: each lives in its trait's folder.
          error(path, "spec #{entry["path"].inspect} must be inside #{relative(path.dirname)}/")
        elsif !(entry["path"].is_a?(String) && spec_path.file?)
          error(path, "spec #{entry["path"].inspect} does not exist")
        end
        %w[key security].each do |flag|
          error(path, "spec #{entry["path"]}: #{flag} must be true or false") unless [nil, true, false].include?(entry[flag])
        end
        Spec.new(path: relative(spec_path), key: entry["key"] == true, security: entry["security"] == true)
      end
      duplicates = specs.map(&:path).tally.select { |_, count| count > 1 }.keys
      error(path, "specs list #{duplicates.join(", ")} more than once") unless duplicates.empty?
      key_specs = specs.count(&:key)
      error(path, "must have exactly one key spec, has #{key_specs}") unless key_specs == 1
      specs
    end

    def load_strains
      documents("strains", "STRAIN.md").each do |name, path|
        data = front_matter(name, path, "Strain", "strain") or next
        strains[name] = Strain.new(
          name:, title: data["title"], description: data["description"], path: relative(path),
          traits: names(data, path, "traits")
        )
      end
    end

    def validate
      traits.each_value { |trait| validate_trait(trait) }
      validate_acyclic
      strains.each_value { |strain| validate_strain(strain) }
    end

    def validate_trait(trait)
      path = root.join(trait.path)
      if trait.medium?
        error(path, "unknown medium #{trait.medium.inspect}") unless media.key?(trait.medium)
      elsif trait.behavioural? && trait.medium
        error(path, "a behavioural trait has no medium")
      end

      trait.parents.each do |name|
        parent = traits[name]
        if parent.nil?
          error(path, "parent #{name} is not a registered trait")
        elsif trait.behavioural? && parent.medium?
          # Portable strain: a behavioural trait never has a medium trait as a parent.
          error(path, "behavioural trait has medium trait #{name} as a parent (portable strain)")
        elsif trait.medium? && parent.medium != trait.medium
          # Medium pathway: a medium trait may only have parents in the same medium.
          error(path, "medium trait in #{trait.medium} has parent #{name} outside that medium (medium pathway)")
        end
      end
    end

    def validate_acyclic
      traits.each_key do |name|
        error(root.join(traits[name].path), "is its own ancestor (pathway cycle)") if upstream_of(name).include?(name)
      end
    end

    def validate_strain(strain)
      path = root.join(strain.path)
      members = strain.traits
      members.each do |name|
        trait = traits[name]
        if trait.nil?
          error(path, "trait #{name} is not a registered trait")
        elsif trait.medium?
          # Portable strain: a strain has no medium, so only behavioural traits.
          error(path, "medium trait #{name} cannot be in a strain (portable strain)")
        end
      end
      # Unregistered parents are reported on the trait, not again here.
      missing = members.flat_map { |name| upstream_of(name).to_a }.uniq.select { |name| traits.key?(name) } - members
      # Complete strain: a strain contains every trait upstream of its members.
      error(path, "missing upstream traits #{missing.sort.join(", ")} (complete strain)") unless missing.empty?
    end

    def write(db)
      media.each_value do |medium|
        db.execute("INSERT INTO media (name, title, description, path) VALUES (?, ?, ?, ?)",
                   [medium.name, medium.title, medium.description, medium.path])
      end
      traits.each_value do |trait|
        db.execute("INSERT INTO traits (name, kind, medium, title, description, path) VALUES (?, ?, ?, ?, ?, ?)",
                   [trait.name, trait.kind, trait.medium, trait.title, trait.description, trait.path])
      end
      traits.each_value do |trait|
        trait.parents.each { |parent| db.execute("INSERT INTO trait_parents (trait, parent) VALUES (?, ?)", [trait.name, parent]) }
        trait.specs.each do |spec|
          db.execute("INSERT INTO specs (trait, path, key, security) VALUES (?, ?, ?, ?)",
                     [trait.name, spec.path, spec.key ? 1 : 0, spec.security ? 1 : 0])
        end
      end
      strains.each_value do |strain|
        db.execute("INSERT INTO strains (name, title, description, path) VALUES (?, ?, ?, ?)",
                   [strain.name, strain.title, strain.description, strain.path])
        strain.traits.each { |trait| db.execute("INSERT INTO strain_traits (strain, trait) VALUES (?, ?)", [strain.name, trait]) }
      end
    end
  end
end
