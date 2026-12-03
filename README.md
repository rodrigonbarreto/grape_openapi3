# grape_openapi3

[![Gem Version](https://img.shields.io/gem/v/grape_openapi3.svg)](https://rubygems.org/gems/grape_openapi3)
[![Downloads](https://img.shields.io/gem/dt/grape_openapi3.svg)](https://rubygems.org/gems/grape_openapi3)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

Generate **OpenAPI 3.0** documentation directly from your [Grape](https://github.com/ruby-grape/grape) API — no conversion, no middleman, no grape-swagger required.

The gem reads your routes, `params do` blocks, `desc` options, and `Grape::Entity` classes and produces a valid `openapi.json` in one call.

---

## How it works

Most solutions convert Swagger 2.0 → OpenAPI 3.0. This gem skips that entirely.

It reads your Grape API **natively**:

```
Your Grape API
  └── routes          → paths + operationId
  └── params do       → requestBody / query params
  └── desc(...)       → summary, description, tags, responses
  └── Grape::Entity   → components/schemas with $ref
        ↓
    openapi.json  ✅
```

Zero runtime dependencies. Grape and grape-entity are already in your app.

---

## Installation

Add to your `Gemfile`:

```ruby
gem "grape_openapi3"
```

Then:

```bash
bundle install
```

---

## Quick start

Call `GrapeOpenapi3.generate` passing your Grape API class:

```ruby
require "grape_openapi3"
require "json"

doc = GrapeOpenapi3.generate(
  V2::ApiGrape,
  info: {
    title:       "My API",
    version:     "v2",
    description: "API documentation",
  },
  servers: [
    { url: "https://api.example.com/api/v2", description: "Production" },
    { url: "http://localhost:3000/api/v2",   description: "Development" },
  ],
)

File.write("public/openapi.json", JSON.pretty_generate(doc))
```

That's it. Open `public/openapi.json` and you have a valid OpenAPI 3.0 document.

---

## Documenting your endpoints

### Basic desc

```ruby
desc "List all products", {
  success: { code: 200, model: Entities::ProductListEntity, message: "Products returned." },
  failure: [
    { code: 401, message: "Unauthorized" },
  ],
  detail: "Returns a paginated list. Supports filtering by name and category.",
  tags:   ["products"],
  params: {
    page:     { type: Integer, desc: "Page number (default: 1)" },
    per_page: { type: Integer, desc: "Items per page (max: 100)" },
    search:   { type: String,  desc: "Filter by name" },
    active:   { type: Grape::API::Boolean, desc: "Filter by active status" },
  }
}
get do
  # ...
end
```

### Success options

```ruby
# Just the entity — gem picks the HTTP status automatically (POST→201, GET→200, DELETE→204)
success: Entities::ProductEntity

# With explicit code + message
success: { code: 200, message: "Done." }

# Full form: code + entity + message
success: { code: 201, model: Entities::ProductEntity, message: "Product created." }

# Array body: route-level is_array (or is_array: true inside the hash)
desc "List products", success: Entities::ProductEntity, is_array: true

# Several success responses, each with its own body
success: [
  { code: 200, model: Entities::ProductEntity, is_array: true, message: "Imported synchronously" },
  { code: 202, model: Entities::ImportJobEntity, message: "Import queued" },
]
```

A `DELETE` without a success entity is documented as `204 No Content`.

### Failure options (typed error responses)

Error responses can carry a schema too — point them at a `Grape::Entity` with
`model:` (or an inline OpenAPI schema with `schema:`). Without either, a failure
stays a plain description.

```ruby
failure: [
  { code: 401, message: "Unauthorized" },                                  # description only
  { code: 404, message: "Not found",   model: Entities::ErrorEntity },     # $ref to a schema
  { code: 422, message: "Validation",  model: Entities::ValidationErrorEntity },
  { code: 409, message: "Conflict",    schema: { type: "object", properties: { code: { type: "string" } } } },
  [429],                                                                   # no message → "Too Many Requests"
]
```

This lets an OpenAPI → TypeScript/Zod codegen type your error payloads, not just
the success body.

### Params via params do block

```ruby
params do
  requires :name,  type: String,  desc: "Product name"
  requires :price, type: Float,   desc: "Price in USD"
  optional :active, type: Grape::API::Boolean, desc: "Active status"
end
post do
  # ...
end
```

Both styles (`desc params:` hash and `params do` block) are supported and can be mixed.
Prefer one `params do` block per route: declaring the same param in both places
lets the two drift apart.

### Param validations become schema keywords

Grape validations are translated, so the doc tells clients exactly what Grape accepts:

| Grape | OpenAPI |
|---|---|
| `values: %w[a b]` / `values: -> { %w[a b] }` | `enum` (a zero-arity proc is evaluated at generation time) |
| `values: 1..100` / `(1..)` / `(..30)` | `minimum` / `maximum` (never an exploded enum) |
| `values: ->(v) { … }` (validator proc) | omitted — it can't be expressed as a schema |
| `regexp: /\A[a-z]+\z/` | `pattern: "^[a-z]+$"` (Ruby anchors converted to ECMA) |
| `length: { min:, max: }` / `{ is: }` | `minLength`/`maxLength` on strings, `minItems`/`maxItems` on arrays |
| `allow_blank: false` | `minLength: 1` |
| `type: Array[String], values: […]` / `regexp:` | constraint applied to each **item** |
| `types: [Integer, String]` | `oneOf` |
| `type: JSON` / `Array[JSON]` | object-or-array-of-objects / array of objects |
| `documentation: { min_length:, deprecated:, … }` | same keywords as entities (below) |

> For `type: BigDecimal`, Grape requires range bounds of the same type:
> `values: (BigDecimal("0")..)`.

### Header parameters

```ruby
desc "List products", headers: {
  "X-Tenant-Id"  => { description: "Tenant the request acts on", required: true },
  "X-Request-Id" => { description: "Optional trace id" },
}
```

Each header becomes an `in: header` parameter.

---

## Response schemas with Grape::Entity

Entities are automatically converted to `components/schemas` with `$ref`:

```ruby
class ProductEntity < Grape::Entity
  expose :id,          documentation: { type: Integer,  desc: "Product ID",   required: true }
  expose :name,        documentation: { type: String,   desc: "Product name", required: true }
  expose :description, documentation: { type: String,   desc: "Description",  nullable: true }
  expose :price,       documentation: { type: Float,    desc: "Price in USD", required: true }
  expose :active,      documentation: { type: :boolean, desc: "Active status" }
end
```

Nested entities with `using:` are picked up automatically and generate their own `$ref`:

```ruby
class OrderEntity < Grape::Entity
  expose :id,      documentation: { type: Integer, desc: "Order ID" }
  expose :product, using: ProductEntity,
         documentation: { desc: "The ordered product", nullable: true }
end
```

A nullable `$ref` is emitted as `anyOf: [{ $ref }, { type: object, nullable: true, enum: [null] }]`.
In OpenAPI 3.0.3 `nullable` only widens a `type` declared in the same schema, so
the common `allOf: [$ref] + nullable: true` form actually **rejects** `null` in
strict validators (`json_schemer`, `committee`, …).

Array responses via `is_array: true`:

```ruby
class ProductListEntity < Grape::Entity
  expose :data, using: ProductEntity,
         documentation: { type: ProductEntity, is_array: true, desc: "Products", required: true }
  expose :total, documentation: { type: Integer, desc: "Total records", required: true }
end
```

### Block, merged and conditional exposures

```ruby
class ArticleEntity < BaseEntity                    # inherited exposures are included
  # Block exposure → inline object with its own `required` list
  expose :stats, documentation: { desc: "Engagement", required: true } do
    expose :views,  documentation: { type: Integer, required: true }
    expose :rating, documentation: { type: Float }
  end

  # merge: true → AuditEntity's fields land directly on ArticleEntity
  expose :audit, using: AuditEntity, merge: true

  # Conditional (if:/unless:) → documented, but never `required` (it may be absent)
  expose :internal_notes, if: ->(_, opts) { opts[:admin] },
                          documentation: { type: String, required: true }
end
```

### Entity documentation keywords

| `documentation:` key | OpenAPI | Lands on |
|---|---|---|
| `type`, `desc`, `required`, `nullable` | `type`, `description`, `required`, `nullable` | property |
| `values:` / `enum:` (list, Range, lazy proc) | `enum` / `minimum` + `maximum` | value* |
| `format`, `minimum`, `maximum` | same | value* |
| `min_length`, `max_length`, `pattern` (Regexp or String), `multiple_of` | `minLength`, `maxLength`, `pattern`, `multipleOf` | value* |
| `min_items`, `max_items`, `unique_items` | `minItems`, `maxItems`, `uniqueItems` | array |
| `read_only`, `write_only`, `deprecated` | `readOnly`, `writeOnly`, `deprecated` | property |
| `default`, `example` | same | property |

\* the property itself, or its `items` for an array of scalars (`type: [String]`).
camelCase keys (`minLength`, `readOnly`, …) are accepted too.

---

## Authentication / Security

```ruby
doc = GrapeOpenapi3.generate(
  V2::ApiGrape,
  info: { title: "My API", version: "v2" },
  servers: [{ url: "https://api.example.com/api/v2" }],
  security_schemes: {
    Bearer: {
      type:         "http",
      scheme:       "bearer",
      bearerFormat: "JWT",
      description:  "Pass your JWT token in the Authorization header.",
    },
  },
  security: [{ Bearer: [] }],
)
```

When `security` is set, a `401 Unauthorized` response is **automatically added** to every endpoint. Routes that explicitly set `security: []` are treated as public and skip the 401.

> **Server URL:** generated paths already include the Grape `prefix`/`version`
> (e.g. `/api/v1/products`). The server URL should only add the path where
> `config/routes.rb` mounts the API (nothing if it's mounted at `/`) — otherwise
> Swagger UI's "Try it out" calls `/api/v1/api/v1/products`.

---

## operationId

Every operation gets a unique `operationId` automatically derived from the HTTP method and path:

| Method | Path | operationId |
|--------|------|-------------|
| GET | `/products` | `listProducts` |
| POST | `/products` | `createProduct` |
| GET | `/products/{id}` | `getProduct` |
| PUT | `/products/{id}` | `updateProduct` |
| DELETE | `/products/{id}` | `deleteProduct` |
| GET | `/products/{id}/images` | `listProductImages` |
| PATCH | `/products/{id}` (next to a PUT) | `patchProduct` |

operationIds are always unique: when two operations would get the same id, `PUT`
keeps `update…` and the other falls back to its HTTP verb (then a numeric suffix).
Set one explicitly with `nickname:` (or `operation_id:`):

```ruby
desc "Publish a product", nickname: "publishProduct"
```

This makes Postman imports, SDK generators, and Redoc anchors work out of the box.

---

## Strict mode

By default, anything the generator can't type is documented as a `string`
without complaint. Strict mode reports those gaps instead:

```ruby
GrapeOpenapi3.generate(API, info: { … }, strict: :warn)  # one warning per gap on stderr
GrapeOpenapi3.generate(API, info: { … }, strict: true)   # raises GrapeOpenapi3::StrictModeError
```

```
ProductEntity.created_at: no documentation type — documented as string
ProductEntity.amount: unknown type Money — documented as string
ProductEntity.owner: using: Missing::Entity cannot be resolved — documented as object
ProductEntity.stats.views: no documentation type — documented as string
GET /products/{id}: param id has no type — documented as string
GET /health: 200 response has no schema
```

A good setup is `strict: true` in CI / your rake task and the default in the
live endpoint. An unresolvable `using:` is always emitted as a plain object
(never a broken `$ref`), strict or not.

---

## Testing your docs

`example/rails_app/spec/` shows a contract-test pattern worth copying: call every
endpoint for real and validate each response body against the generated document
with [`json_schemer`](https://github.com/davishmcclurg/json_schemer), in strict
mode (`additionalProperties: false` on the test copy), so a field the API returns
but the entity doesn't declare fails the build:

```ruby
expect(response).to match_openapi_contract("get", "/api/v1/products/{id}")
```

---

## Rails integration

### Generate the rake task

```bash
rails generate grape_openapi3:install "V2::ApiGrape"
```

This creates `lib/tasks/openapi.rake` in your project. Then run:

```bash
bundle exec rake openapi:generate

# Override the server URL at runtime
OPENAPI_SERVER_URL=https://api.example.com/api/v2 bundle exec rake openapi:generate
```

### Serve Swagger UI (zero dependencies)

Create `public/swagger.html`:

```html
<!DOCTYPE html>
<html>
<head>
  <title>API Docs</title>
  <link rel="stylesheet" href="https://unpkg.com/swagger-ui-dist@5/swagger-ui.css" />
</head>
<body>
  <div id="swagger-ui"></div>
  <script src="https://unpkg.com/swagger-ui-dist@5/swagger-ui-bundle.js"></script>
  <script>
    SwaggerUIBundle({ url: "/openapi.json", dom_id: "#swagger-ui" });
  </script>
</body>
</html>
```

Rails serves `public/` as static files automatically. Navigate to `http://localhost:3000/swagger.html`.

---

## Example project

The `example/rails_app/` folder is a complete, runnable **Rails 8 + Grape** API you
can use to see everything in action. It models a small real-world domain:

- **`Product`** — CRUD resource (`/api/v1/products`) with `PUT` and `PATCH`,
  paginated/filterable/sortable list, param constraints and a documented header
- **`Category`** — `Product belongs_to :category`, exposed as a **nullable nested entity**;
  `/api/v1/categories` (conditional `products_count`) and `/categories/{id}/products`
- **Typed errors** — `404`/`422` responses carry `ErrorEntity` / `ValidationErrorEntity`
- **Live docs** — the OpenAPI JSON is served dynamically by a mounted endpoint
  (`V1::OpenapiDoc`), no build step required
- **Contract tests** — every endpoint called for real and validated against the doc,
  plus a strict-mode check

### Run it

```bash
cd example/rails_app
bundle install
bin/rails db:prepare        # create + migrate + seed (5 categories, 20 products)
bin/rails server
bundle exec rspec           # contract tests
```

### What to open

| URL | What you get |
|---|---|
| `http://localhost:3000/swagger.html` | **Swagger UI** — browse and try every endpoint |
| `http://localhost:3000/api/v1/openapi` | the **OpenAPI 3.0 JSON**, generated live from the routes |
| `http://localhost:3000/api/v1/products` | the actual API — note `category` comes back as `{ id, name }` |

### Things to notice in the docs

- `ProductEntity.category` is a nullable `$ref` to `CategoryEntity` (the `belongs_to`).
- `POST /api/v1/products` shows the `422` response with a **typed body**, and its
  params carry `minLength`/`maxLength`/`minimum` from the Grape validations.
- `PUT` and `PATCH /api/v1/products/{id}` get distinct operationIds.
- Edit an entity or route, refresh `/swagger.html` — the doc updates immediately
  (it's generated per request; no rake step needed).

### Static doc (optional)

If you'd rather serve a static file (e.g. for hosting), there's also a rake task:

```bash
bundle exec rake openapi:generate           # writes public/openapi.json (strict mode)
OPENAPI_SERVER_URL=https://api.example.com bundle exec rake openapi:generate
```

There's also a dependency-free plain-Grape example at `example/` (run
`bundle exec ruby example/generate.rb` to produce `example/openapi.json`). It is
the **catalog of every feature** — each line of `example/api.rb` and
`example/entities.rb` is commented with what it becomes in the doc: nested and
array-of-object params, multipart uploads, multiple success responses, block /
merged / conditional exposures, every documentation keyword, variant and JSON
types, `nickname:`, a public `security: []` route and collision-free schema naming.
It is generated with `strict: true`.

---

## Type reference

| Ruby / Grape type | OpenAPI schema |
|---|---|
| `String` / `Symbol` | `{ "type": "string" }` |
| `Integer` | `{ "type": "integer" }` |
| `Float` | `{ "type": "number", "format": "float" }` |
| `BigDecimal` | `{ "type": "number", "format": "double" }` |
| `Numeric` | `{ "type": "number" }` |
| `Date` | `{ "type": "string", "format": "date" }` |
| `DateTime` / `Time` | `{ "type": "string", "format": "date-time" }` |
| `Grape::API::Boolean` / `:boolean` | `{ "type": "boolean" }` |
| `File` | `{ "type": "string", "format": "binary" }` (multipart body) |
| `Hash` | `{ "type": "object" }` |
| `JSON` | `{ "oneOf": [object, array of objects] }` |
| `[String]` / `Array[Integer]` | `{ "type": "array", "items": { ... } }` |
| `[Integer, String]` / `types: [...]` | `{ "oneOf": [ ... ] }` |
| `"string"`, `"integer"`, `"number"`, `"boolean"`, `"object"`, `"array"` | the same OpenAPI type |

Anything else is documented as `string` — use [strict mode](#strict-mode) to catch it.

> A `BigDecimal` attribute serializes to a JSON **string** (`"29.9"`). If an entity
> documents it as a number, convert it: `expose(:price, documentation: { type: Float }) { |p, _| p.price.to_f }`.

---

## License

MIT — © [Rodrigo Barreto](https://github.com/rodrigonbarreto)
