# frozen_string_literal: true

require "sqlite3"

module Foundry
  # The catalogue database, foundry.sqlite3: media, traits, their pathway
  # edges and specs, and strains. Built by Foundry::Registration; read here.
  #
  # Traits are keyed by name for now. CONTEXT.md says a trait's id is the
  # commit SHA that introduced it; that needs git history and is left for later.
  class Catalogue
    # Raised by pathway queries for a trait, strain or medium the catalogue
    # does not have, or a trait outside the given scope.
    class Error < StandardError; end
    class NotFound < Error; end
    class OutOfScope < Error; end

    SCHEMA = <<~SQL
      CREATE TABLE media (
        name        TEXT PRIMARY KEY,
        title       TEXT NOT NULL,
        description TEXT,
        path        TEXT NOT NULL
      );

      CREATE TABLE traits (
        name        TEXT PRIMARY KEY,
        kind        TEXT NOT NULL CHECK (kind IN ('behavioural', 'medium')),
        medium      TEXT REFERENCES media (name),
        title       TEXT NOT NULL,
        description TEXT,
        path        TEXT NOT NULL,
        -- A medium trait belongs to exactly one medium; a behavioural trait to none.
        CHECK ((kind = 'medium') = (medium IS NOT NULL))
      );

      -- Pathway edges: parent is upstream of trait.
      CREATE TABLE trait_parents (
        trait  TEXT NOT NULL REFERENCES traits (name),
        parent TEXT NOT NULL REFERENCES traits (name),
        PRIMARY KEY (trait, parent),
        CHECK (trait <> parent)
      );
      CREATE INDEX trait_parents_parent ON trait_parents (parent);

      CREATE TABLE specs (
        id       INTEGER PRIMARY KEY,
        trait    TEXT NOT NULL REFERENCES traits (name),
        path     TEXT NOT NULL UNIQUE,
        key      INTEGER NOT NULL DEFAULT 0 CHECK (key IN (0, 1)),
        security INTEGER NOT NULL DEFAULT 0 CHECK (security IN (0, 1))
      );
      -- One key spec per trait.
      CREATE UNIQUE INDEX specs_one_key_per_trait ON specs (trait) WHERE key = 1;

      CREATE TABLE strains (
        name        TEXT PRIMARY KEY,
        title       TEXT NOT NULL,
        description TEXT,
        path        TEXT NOT NULL
      );

      CREATE TABLE strain_traits (
        strain TEXT NOT NULL REFERENCES strains (name),
        trait  TEXT NOT NULL REFERENCES traits (name),
        PRIMARY KEY (strain, trait)
      );
    SQL

    def self.create(path)
      db = SQLite3::Database.new(path.to_s)
      db.execute("PRAGMA foreign_keys = ON")
      db.execute_batch(SCHEMA)
      new(db)
    end

    def self.open(path = DEFAULT_DATABASE)
      raise Errno::ENOENT, "#{path} (run bin/register)" unless File.exist?(path.to_s)

      db = SQLite3::Database.new(path.to_s, readonly: true)
      db.execute("PRAGMA foreign_keys = ON")
      new(db)
    end

    attr_reader :db

    def initialize(db)
      @db = db
      @db.results_as_hash = true
    end

    def close
      db.close
    end

    def media
      db.execute("SELECT * FROM media ORDER BY name")
    end

    def traits
      db.execute("SELECT * FROM traits ORDER BY name")
    end

    def trait(name)
      db.get_first_row("SELECT * FROM traits WHERE name = ?", [name])
    end

    # Direct parents only; see #upstream for the transitive set.
    def parents(name)
      db.execute("SELECT parent FROM trait_parents WHERE trait = ? ORDER BY parent", [name]).map { |row| row["parent"] }
    end

    def specs(trait)
      db.execute("SELECT * FROM specs WHERE trait = ? ORDER BY path", [trait])
    end

    def key_spec(trait)
      db.get_first_row("SELECT * FROM specs WHERE trait = ? AND key = 1", [trait])
    end

    def strains
      db.execute("SELECT * FROM strains ORDER BY name")
    end

    def strain_traits(strain)
      db.execute("SELECT trait FROM strain_traits WHERE strain = ? ORDER BY trait", [strain]).map { |row| row["trait"] }
    end

    # Pathway queries. Transitive, excluding the trait itself, sorted by name.
    # UNION (not UNION ALL) collapses diamonds; registration rejects cycles.

    # Every trait upstream of `name`: its parents, their parents, and so on.
    def upstream(name)
      require_trait!(name)
      names(<<~SQL, name)
        WITH RECURSIVE up(name) AS (
          SELECT parent FROM trait_parents WHERE trait = ?
          UNION
          SELECT trait_parents.parent FROM trait_parents JOIN up ON trait_parents.trait = up.name
        )
        SELECT name FROM up ORDER BY name
      SQL
    end

    # Every trait downstream of `name`: its children, their children, and so on.
    def downstream(name)
      require_trait!(name)
      names(<<~SQL, name)
        WITH RECURSIVE down(name) AS (
          SELECT trait FROM trait_parents WHERE parent = ?
          UNION
          SELECT trait_parents.trait FROM trait_parents JOIN down ON trait_parents.parent = down.name
        )
        SELECT name FROM down ORDER BY name
      SQL
    end

    # The traits of a specimen grown from `strain` in `medium`: the strain's
    # traits plus the medium's traits, sorted by name.
    def specimen_traits(strain:, medium:)
      raise NotFound, "unknown strain: #{strain}" unless db.get_first_value("SELECT 1 FROM strains WHERE name = ?", [strain])
      raise NotFound, "unknown medium: #{medium}" unless db.get_first_value("SELECT 1 FROM media WHERE name = ?", [medium])

      names(<<~SQL, strain, medium)
        SELECT trait AS name FROM strain_traits WHERE strain = ?
        UNION
        SELECT name FROM traits WHERE medium = ?
        ORDER BY name
      SQL
    end

    # The key specs a mutant of `name` must pass, for a specimen grown from
    # `strain` in `medium` (Independence rule in CONTEXT.md). Rows of the specs
    # table, sorted by trait; paths are relative to the foundry root.
    #
    # A medium trait's specs are payload: its template copies them into the
    # specimen (traits/<name>/rails/spec/x_spec.rb lands at spec/x_spec.rb), so
    # the screen runner runs the specimen's copy, not foundry's. The catalogue
    # does not record that mapping yet; the specimen manifest (step 4) should.
    def required_key_specs(name, strain:, medium:)
      require_trait!(name)
      required_key_specs_within(name, specimen_traits(strain:, medium:))
    end

    # As #required_key_specs, with the scope given as trait names: the key
    # specs of every trait in `scope` that is neither `name` nor downstream of
    # it. `name` must be in `scope`.
    def required_key_specs_within(name, scope)
      require_trait!(name)
      scope = scope.uniq
      scope.each { |trait| require_trait!(trait) }
      raise OutOfScope, "trait #{name} is not in scope: #{scope.sort.join(", ")}" unless scope.include?(name)

      traits = scope - [name] - downstream(name)
      return [] if traits.empty?

      db.execute(<<~SQL, traits)
        SELECT * FROM specs WHERE key = 1 AND trait IN (#{(["?"] * traits.size).join(", ")}) ORDER BY trait
      SQL
    end

    private

    def require_trait!(name)
      raise NotFound, "unknown trait: #{name}" unless trait(name)
    end

    def names(sql, *binds)
      db.execute(sql, binds).map { |row| row["name"] }
    end
  end
end
