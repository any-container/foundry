# frozen_string_literal: true

# Foundry's own test suite: tooling and catalogue checks.
#
# Trait specs under traits/<name>/<stack>/spec/ are payload. They are copied
# into a host app and run there (they need its rails_helper), so this suite
# does not load them. RSpec's default pattern, spec/**/*_spec.rb, only matches
# this folder.

require "pathname"
require "tmpdir"
require "foundry"

FOUNDRY_ROOT = Pathname(__dir__).parent.freeze
FIXTURES = FOUNDRY_ROOT.join("spec/fixtures").freeze

RSpec.configure do |config|
  config.expect_with :rspec do |expectations|
    expectations.include_chain_clauses_in_custom_matcher_descriptions = true
  end

  config.mock_with :rspec do |mocks|
    mocks.verify_partial_doubles = true
  end

  config.shared_context_metadata_behavior = :apply_to_host_groups
  config.disable_monkey_patching!
  config.warnings = true
  config.order = :random
  Kernel.srand config.seed
end
