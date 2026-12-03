# Products API — `grape_openapi3` live example

A small but complete **Rails 8 + Grape** API that shows
[`grape_openapi3`](../../README.md) generating **OpenAPI 3.0** documentation
straight from your Grape routes — serving it through **Swagger UI** with zero
extra build steps, and **proving it matches the real API** with contract tests.

No `grape-swagger`. No Swagger 2.0 → 3.0 conversion. The doc is generated **live,
on each request**, directly from your `params do` blocks, `desc` options and
`Grape::Entity` classes.

```
GET /api/v1/openapi   →  GrapeOpenapi3.generate(V1::Base, …)  →  valid OpenAPI 3.0 JSON
GET /swagger.html     →  Swagger UI pointed at that JSON
bundle exec rspec     →  every endpoint called for real, every response validated against that JSON
```

---

## What this example shows off

| Feature | Where to look |
|---|---|
| OpenAPI 3.0 generated **live** from routes | `app/api/v1/openapi_doc.rb`, `openapi_document.rb` |
| Swagger UI, zero dependencies | `public/swagger.html` |
| CRUD with `PUT` (replace) **and** `PATCH` (partial) — distinct operationIds | `app/api/v1/products.rb` |
| Param constraints → schema keywords: `values:` ranges/lists, `length:`, `allow_blank:` | `products.rb` `params do` blocks |
| Documented request header (`X-Request-Id`) | `products.rb` `headers:` |
| Nested entity via `belongs_to`, **nullable** (`anyOf [$ref, null]`) | `entities/product_entity.rb` |
| Computed field and block exposure (`links.self`) | `entities/product_entity.rb` |
| Conditional exposure (`products_count` only on `GET /categories`) | `entities/category_entity.rb` |
| Nested resource returning an array (`/categories/{id}/products`) | `app/api/v1/categories.rb` |
| **Typed** error responses (`404`/`422` carry a schema) | `failure:` blocks |
| Bearer (JWT) security scheme + automatic `401` | `openapi_document.rb` |
| **Contract tests**: real responses validated against the doc | `spec/requests/openapi_contract_spec.rb` |
| **Strict mode**: fails on untyped fields/params | contract spec + `lib/tasks/openapi.rake` |
| Static generation via rake (for CI / hosting) | `lib/tasks/openapi.rake` |

---

## The domain

A tiny e-commerce slice:

- **`Product`** — full CRUD at `/api/v1/products` (list is paginated, filterable, sortable)
- **`Category`** — `Product belongs_to :category`, exposed as a **nested entity**
  (it comes back as `{ "id": 1, "name": "Electronics" }` inside each product, or `null`)
- **`/api/v1/categories`** — every category with its product count, and each
  category's products at `/api/v1/categories/{id}/products`

Seeds give you **5 categories** and **20 products** to click around in Swagger UI.

---

## Run it

```bash
cd example/rails_app
bundle install
bin/rails db:prepare      # create + migrate + seed
bin/rails server
```

Then open these URLs:

| URL | What you get |
|---|---|
| **http://localhost:3000/swagger.html** | **Swagger UI** — browse & "Try it out" on every endpoint |
| http://localhost:3000/api/v1/openapi | the raw **OpenAPI 3.0 JSON**, generated live from the routes |
| http://localhost:3000/api/v1/products?sort=price&per_page=5 | the actual API |
| http://localhost:3000/api/v1/categories | categories with `products_count` |

> Edit an entity or a route, hit refresh on `/swagger.html` — the doc updates
> immediately. It's generated per request; there's no build step to re-run.

---

## How the docs are wired up

### 1. One document, built in one place

`app/api/v1/openapi_document.rb` holds the whole configuration, so the live
endpoint, the rake task and the contract tests all use the **same** document:

```ruby
module V1
  module OpenapiDocument
    def self.build(base_url, strict: false)
      GrapeOpenapi3.generate(
        V1::Base,
        strict: strict,
        info: { title: "Products API", version: "v1", description: "…" },
        # Host only — generated paths already include /api/v1, so don't repeat it here.
        servers: [{ url: base_url, description: "This server" }],
        tags: [
          { name: "products",   description: "Product management" },
          { name: "categories", description: "Product categories" },
        ],
        security_schemes: {
          "Bearer" => { type: "http", scheme: "bearer", bearerFormat: "JWT" },
        },
        security: [{ "Bearer" => [] }],
      )
    end
  end
end
```

`app/api/v1/openapi_doc.rb` serves it (`hidden: true` keeps that route out of the doc):

```ruby
desc "OpenAPI 3.0 document for the v1 API", hidden: true
get "/openapi" do
  V1::OpenapiDocument.build(request.base_url)
end
```

Because `security` is set, every endpoint automatically gets a `401 Unauthorized`
response. Public routes can opt out with `security: []`.

### 2. Swagger UI

`public/swagger.html` is a static page Rails serves automatically. It loads
Swagger UI from a CDN and points it at the live endpoint above — nothing to
install:

```html
<script>
  SwaggerUIBundle({
    url: "/api/v1/openapi",
    dom_id: "#swagger-ui",
    deepLinking: true,
  });
</script>
```

> **Prefer a gem?** You can also serve the UI with **`rswag-ui`** instead of this
> plain HTML — that's what the real `ez-plan-be` app does (it already had `rswag`
> for its legacy Swagger 2.0 specs). Add `gem "rswag-ui"`, mount it
> (`mount Rswag::Ui::Engine => "/api-docs"`) and point it at the **same** live
> endpoint:
>
> ```ruby
> # config/initializers/rswag_ui.rb
> Rswag::Ui.configure do |c|
>   c.swagger_endpoint "/api/v1/openapi", "Products API V1 (OpenAPI 3.0)"
> end
> ```
>
> Both read the identical JSON from `GrapeOpenapi3` — `rswag-ui` just adds a
> built-in mount point and a multi-version document selector. This example sticks
> with the plain HTML on purpose, to keep it **zero extra dependencies**.

---

## Documenting an endpoint

Everything Swagger UI shows comes from the `desc` block and `params do` in
`app/api/v1/products.rb`. For example, **list products**:

```ruby
desc "List products", {
  success: { code: 200, model: Entities::ProductListEntity, message: "Paginated list of products" },
  failure: [{ code: 422, message: "Invalid query parameters", model: Entities::ValidationErrorEntity }],
  headers: { "X-Request-Id" => { description: "Optional client trace id" } },  # → header parameter
  tags:    ["products"],
}
params do
  optional :page,     type: Integer, default: 1,  values: (1..),  desc: "Page number"     # → minimum: 1
  optional :per_page, type: Integer, default: 20, values: 1..100, desc: "Items per page"  # → minimum/maximum
  optional :search,   type: String,  length: { max: 100 }, allow_blank: false              # → minLength/maxLength
  optional :sort,     type: String,  default: "newest", values: %w[name price newest]      # → enum
end
```

Each Grape validation becomes a schema keyword, so the doc tells clients exactly
what Grape will accept — and the `422` carries the full `ValidationErrorEntity`
schema, so an OpenAPI → TypeScript/Zod codegen can type your **error** payloads too.

> `type: BigDecimal` params need `BigDecimal` range bounds
> (`values: (BigDecimal("0")..)`) — Grape rejects `(0..)` for them.

### Entities

```ruby
class ProductEntity < Grape::Entity
  expose :price, documentation: { type: Float, desc: "Price in USD", required: true, minimum: 0 } do |product, _|
    product.price.to_f   # DB decimal → BigDecimal → JSON *string* otherwise
  end

  # belongs_to, may be null → anyOf [$ref CategoryEntity, null]
  expose :category, using: CategoryEntity, documentation: { desc: "Product category", required: true, nullable: true }

  # block exposure → inline nested object
  expose :links, documentation: { desc: "Related resources", required: true } do
    expose :self, documentation: { type: String, format: "uri-reference", required: true } do |product, _|
      "/api/v1/products/#{product.id}"
    end
  end
end
```

---

## Contract tests

```bash
bundle exec rspec
```

`spec/requests/openapi_contract_spec.rb` calls **every endpoint for real** (happy
paths and every error path) and checks each response against the generated doc:

- the returned status must be **documented** for that operation;
- the body must match that status's schema — **strictly**: a field the API returns
  but its entity doesn't declare fails the test (`additionalProperties: false` is
  added in the test copy of the doc);
- every documented operation must have at least one scenario;
- the doc must have **no documentation gaps** (`strict: true`: no untyped
  exposures or params, no unknown types).

These tests caught two real bugs while building this example: `price` came back
as a string (`"29.9"`) while documented as a number, and an unknown `category_id`
raised a foreign-key error (500) instead of a `422`.

The matcher lives in `spec/support/openapi_contract.rb` (uses `json_schemer`):

```ruby
expect(response).to match_openapi_contract("get", "/api/v1/products/{id}")
```

---

## Static doc (optional, for CI / hosting)

If you'd rather serve a pre-built file instead of generating it per request,
there's a rake task that writes `public/openapi.json` (in strict mode — it fails
on documentation gaps):

```bash
bundle exec rake openapi:generate

# Override the server for a deployed environment (host only — paths already include /api/v1):
OPENAPI_SERVER_URL=https://api.example.com bundle exec rake openapi:generate
```

The gem's CI regenerates it and fails if the committed file is stale.

---

## Project layout

```
app/api/v1/
├── base.rb                        # mounts everything under /api/v1
├── openapi_document.rb            # the OpenAPI config — one place
├── openapi_doc.rb                 # GET /api/v1/openapi  → live OpenAPI 3.0
├── products.rb                    # products CRUD (PUT + PATCH)
├── categories.rb                  # categories + /categories/{id}/products
└── entities/
    ├── product_entity.rb          # nullable $ref, computed field, block exposure
    ├── category_entity.rb         # conditional exposure (products_count)
    ├── product_list_entity.rb     # paginated list wrapper
    ├── error_entity.rb            # { "error": "…" }            (404 body)
    └── validation_error_entity.rb # { "errors": ["…"] }         (422 body)

spec/
├── requests/openapi_contract_spec.rb  # every endpoint vs. the doc
└── support/openapi_contract.rb        # match_openapi_contract matcher

public/swagger.html                # Swagger UI (CDN, zero deps)
lib/tasks/openapi.rake             # static generation task
```

---

For the full gem documentation — every `desc`/`success`/`failure` option, the
type reference, `operationId` rules, strict mode and security config — see the
[top-level README](../../README.md).
