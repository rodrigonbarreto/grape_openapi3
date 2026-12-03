#!/usr/bin/env ruby
# frozen_string_literal: true
#
# Run from gem root:
#   bundle exec ruby example/generate.rb
#
# Writes: example/openapi.json

require "json"
require_relative "document"

doc = ProductsAPI.openapi_document

output = File.join(__dir__, "openapi.json")
File.write(output, "#{JSON.pretty_generate(doc)}\n")
puts "Written to #{output}"
puts "  #{doc['paths'].size} paths"
puts "  #{doc.dig('components', 'schemas')&.size || 0} schemas"
