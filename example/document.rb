# frozen_string_literal: true

require_relative "../lib/grape_openapi3"
require_relative "api"

module ProductsAPI
  # The OpenAPI document for the example API. Shared by example/generate.rb
  # (writes example/openapi.json) and the snapshot spec (checks it is current).
  def self.openapi_document
    GrapeOpenapi3.generate(
      ProductsAPI::API,
      info: {
        title:       "Products API",
        version:     "v1",
        description: "A simple CRUD API for products, built with Grape.",
      },
      servers: [
        { url: "https://api.example.com", description: "Production" },
        { url: "http://localhost:3000",   description: "Development" },
      ],
      security_schemes: {
        "Bearer" => {
          type:         "http",
          scheme:       "bearer",
          bearerFormat: "JWT",
          description:  "Pass your JWT token in the Authorization header.",
        },
      },
      security: [{ "Bearer" => [] }],
      tags: [
        { name: "products", description: "Product management" },
        { name: "reports",  description: "Reporting endpoints" },
        { name: "system",   description: "Operational endpoints" },
      ],
      # Fail on documentation gaps (untyped fields/params, unknown types, …)
      # instead of silently documenting them as strings.
      strict: true,
    )
  end
end
