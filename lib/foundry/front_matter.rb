# frozen_string_literal: true

require "date"
require "yaml"

module Foundry
  # Reads the YAML front matter at the top of a Markdown file: a `---` line,
  # YAML, and a closing `---` line. LF or CRLF line endings.
  module FrontMatter
    PATTERN = /\A---\r?\n(.*?)\r?\n---[ \t]*(?:\r?\n|\z)/m
    PERMITTED_CLASSES = [Date, Time].freeze

    module_function

    # Returns the front matter as a Hash, or nil when the text has none (no
    # opening `---`, or no closing `---`).
    def parse(text)
      match = PATTERN.match(text)
      return nil unless match

      data = YAML.safe_load(match[1], permitted_classes: PERMITTED_CLASSES)
      data.is_a?(Hash) ? data : nil
    end

    def read(path)
      parse(File.read(path, encoding: "UTF-8"))
    end
  end
end
