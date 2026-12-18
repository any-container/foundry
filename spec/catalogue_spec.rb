# frozen_string_literal: true

# Registers foundry's own catalogue (media/, traits/, strains/) into a temp
# database, as bin/register does into foundry.sqlite3.
RSpec.describe "the foundry catalogue" do
  around do |example|
    Dir.mktmpdir do |dir|
      @database = File.join(dir, "foundry.sqlite3")
      example.run
    end
  end

  let(:catalogue) { Foundry::Catalogue.open(@database) }

  before { Foundry::Registration.register(root: FOUNDRY_ROOT, database: @database) }
  after { catalogue.close }

  it "registers Ruby on Rails as a medium" do
    expect(catalogue.media).to contain_exactly(include("name" => "ruby_on_rails", "title" => "Ruby on Rails"))
  end

  it "registers routing_and_service_architecture as a medium trait of Ruby on Rails, with its key spec" do
    expect(catalogue.trait("routing_and_service_architecture")).to include("kind" => "medium", "medium" => "ruby_on_rails")
    expect(catalogue.key_spec("routing_and_service_architecture")).to include(
      "path" => "traits/routing_and_service_architecture/rails/spec/architecture/standards_spec.rb"
    )
  end

  it "registers the bare strain, with no behavioural traits" do
    expect(catalogue.strains.map { |strain| strain["name"] }).to eq(%w[bare])
    expect(catalogue.strain_traits("bare")).to be_empty
  end
end
