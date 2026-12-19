# frozen_string_literal: true

# Foundry's Ruby library. Require it with `require "foundry"` (add lib/ to the
# load path, as RSpec and bin/register do).
module Foundry
  ROOT = File.expand_path("..", __dir__)
  DEFAULT_DATABASE = File.join(ROOT, "foundry.sqlite3")

  # Catalogue paths (spec paths, trait paths) are relative to the catalogue
  # root. Resolves one to an absolute path; `root` defaults to foundry's.
  def self.absolute_path(path, root: ROOT)
    File.expand_path(path, root.to_s)
  end
end

require_relative "foundry/front_matter"
require_relative "foundry/catalogue"
require_relative "foundry/registration"
