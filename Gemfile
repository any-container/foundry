# frozen_string_literal: true

source "https://rubygems.org"

# Any 3.4.x. .ruby-version pins the local patch; CI takes the latest 3.4
# (ruby/setup-ruby only builds the latest patch for newer runner images).
ruby "~> 3.4.0"

# Catalogue database (foundry.sqlite3). Native gem with precompiled platform
# variants; Gemfile.lock lists the platforms so CI installs the prebuilt one.
gem "sqlite3", "~> 2.7"

group :test do
  gem "rspec", "~> 3.13"
end
