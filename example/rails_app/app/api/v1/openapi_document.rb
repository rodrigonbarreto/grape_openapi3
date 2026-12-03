module V1
  # The OpenAPI 3.0 document for the v1 API. Shared by the /api/v1/openapi
  # endpoint and the contract specs, so both always see the same document.
  module OpenapiDocument
    # strict: true raises on documentation gaps (untyped fields/params, …).
    # The contract specs use it; the served endpoint never raises.
    def self.build(base_url, strict: false)
      GrapeOpenapi3.generate(
        V1::Base,
        strict: strict,
        info: {
          title:       "Products API",
          version:     "v1",
          description: "A CRUD API for products, built with Grape + Rails.",
        },
        # Host only — the generated paths already include the /api/v1 prefix,
        # so adding it here too would double it (/api/v1/api/v1/products).
        servers: [{ url: base_url, description: "This server" }],
        tags: [
          { name: "products",   description: "Product management" },
          { name: "categories", description: "Product categories" },
        ],
        security_schemes: {
          "Bearer" => { type: "http", scheme: "bearer", bearerFormat: "JWT",
                        description: "Pass your JWT token in the Authorization header." },
        },
        security: [{ "Bearer" => [] }],
      )
    end
  end
end
