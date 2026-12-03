namespace :openapi do
  desc <<~DESC
    Generate OpenAPI 3.0 JSON documentation (same document as GET /api/v1/openapi).

    ENV vars:
      OPENAPI_SERVER_URL   — server URL, host only (default: http://localhost:3000).
                             The generated paths already include /api/v1.
      OPENAPI_OUTPUT_PATH  — output file path (default: public/openapi.json)

    Example:
      OPENAPI_SERVER_URL=https://api.example.com bundle exec rake openapi:generate
  DESC
  task generate: :environment do
    require "json"

    output_path = ENV.fetch("OPENAPI_OUTPUT_PATH", Rails.root.join("public", "openapi.json").to_s)
    server_url  = ENV.fetch("OPENAPI_SERVER_URL", "http://localhost:3000")

    # strict: true — fail the build on documentation gaps instead of shipping guesses.
    doc = V1::OpenapiDocument.build(server_url, strict: true)

    File.write(output_path, "#{JSON.pretty_generate(doc)}\n")
    puts "Written to #{output_path}"
    puts "  #{doc.dig('paths')&.size || 0} paths"
    puts "  #{doc.dig('components', 'schemas')&.size || 0} schemas"
  end
end
