# frozen_string_literal: true

require "sqlite3"

module Foundry
  # The catalogue database, foundry.sqlite3: media, traits, their pathway
  # edges and specs, and strains. Built by Foundry::Registration; read here.
  #
  # Traits are keyed by name for now. CONTEXT.md says a trait's id is the
  # commit SHA that introduced it; that needs git history and is left for later.
  class Catalogue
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

    # Direct parents only. Transitive upstream/downstream are step 3.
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
  end
end
