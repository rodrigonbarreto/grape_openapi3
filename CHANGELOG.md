# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.7] - 2026-12-03

### Added
- **Strict mode**: `generate(..., strict: :warn | true)` reports every documentation
  gap — untyped exposures and params, unknown types, unresolvable `using:` entities,
  `200` responses without a schema — as warnings or a `GrapeOpenapi3::StrictModeError`.
- Entity block exposures (`expose :stats do … end`) become inline object schemas
  with their own `required` list.
- `merge: true` exposures (entity or block) are flattened into the parent schema.
- Entity documentation keywords: `min_length`, `max_length`, `pattern` (Ruby
  `Regexp` converted to ECMA), `multiple_of`, `min_items`, `max_items`,
  `unique_items`, `read_only`, `write_only`, `deprecated` (snake_case or camelCase).
- Param validations become schema keywords: `regexp:` → `pattern`, `length:` →
  `minLength`/`maxLength` (strings) or `minItems`/`maxItems` (arrays),
  `allow_blank: false` → `minLength: 1`; plus the entity keywords inside a param's
  `documentation:` hash.
- `values:` Ranges become `minimum`/`maximum` (endless and beginless ranges too);
  zero-arity procs are evaluated into an `enum`.
- Header parameters from `desc headers: { … }`.
- Several success responses: `success: [{ code: 200, model: … }, { code: 202, … }]`.
- Explicit operationIds with `desc …, nickname:` (or `operation_id:`).
- Variant types (`types: [Integer, String]`) → `oneOf`; `JSON` → object or array
  of objects; `Array[JSON]` → array of objects.
- Lowercase OpenAPI type names (`"integer"`, `"number"`, …) and `Symbol` are
  recognised instead of falling back to `string`.

### Changed
- A nullable `$ref` is now emitted as `anyOf: [$ref, null-only schema]` instead of
  `allOf: [$ref] + nullable: true`, which strict OpenAPI 3.0.3 validators reject
  for `null`.
- operationIds are unique across the document: when a `PATCH` shares a path with a
  `PUT`, the `PUT` keeps `update…` and the `PATCH` becomes `patch…` (then a numeric
  suffix for any remaining clash).
- A `DELETE` without a success entity documents its `204` as "No Content"
  (was "Success").
- The install generator's rake task defaults `OPENAPI_SERVER_URL` to
  `http://localhost:3000`, reports gaps with `strict: :warn`, and explains that the
  server URL must not repeat the Grape prefix already in the paths.

### Fixed
- An endless or beginless `values:` Range (`(0..)`) raised `RangeError` and
  aborted generation; a bounded one was exploded into a huge `enum`.
- A validator proc in `values:` leaked into `enum` as `"#<Proc…>"`.
- `values:` on an array param was applied to the array instead of its items.
- `BigDecimal` / `Rational` bounds and enum values were serialized as JSON strings
  (`"minimum": "0.0"`), making the keyword invalid.
- Failure responses without a message had an empty (invalid) description; they now
  use the HTTP reason phrase ("Conflict", "Bad Request", …).
- `success:` given as an Array was ignored.
- Conditional exposures (`if:`/`unless:`) were marked `required`.
- An unresolvable `using:` entity produced a broken `$ref`; it is now a plain object.

### Example apps
- `example/` is now a catalog of every supported feature, generated with
  `strict: true`.
- `example/rails_app/` adds `PATCH`, categories endpoints, param constraints, a
  documented header, nullable/computed/block/conditional exposures, and
  **contract tests** (`bundle exec rspec`) that validate every real response
  against the generated document. Its rake task no longer doubles `/api/v1` in
  the server URL.

### Development
- Every generated document in the suite is validated against the official
  OpenAPI 3.0 meta-schema (plus unique operationIds, resolvable `$ref`s, sane
  responses); `example/openapi.json` is snapshot-tested.
- CI runs the example Rails app's contract tests and checks its static
  `public/openapi.json` is up to date.

## [0.1.6] - 2026-06-20

### Added
- Typed error responses: `failure` entries can now carry a schema via `model:`
  (a `Grape::Entity`, rendered as a `$ref`) or an inline `schema:`, so an
  OpenAPI → TypeScript/Zod codegen can type error payloads, not just the
  success body.
- Complete, runnable Rails 8 + Grape example app under `example/rails_app/`,
  with a live-generated OpenAPI document and Swagger UI.

## [0.1.5] - 2026-06-20

### Changed
- Maintenance release rolling up the 0.1.4 generation improvements.

## [0.1.4] - 2026-06-20

### Added
- Collision-free schema names: the entity graph reachable from the routes is
  pre-scanned and each entity gets a deterministic, collision-free schema name.
  When two entities share a short name (e.g. `Mentors::MenteeResponse` vs
  `Kids::MenteeResponse`), the shortest disambiguating namespace suffix is used
  instead of one silently overwriting the other. Naming is stable regardless of
  registration order.
- Nested params: flattened Grape bracket keys (`address[street]`, `tags[label]`)
  are reassembled into nested object and array-of-object request-body schemas at
  arbitrary depth.
- Entity value keywords: entity properties support `enum` (via `:values`/`:enum`),
  `format`, `example`, `minimum`, `maximum` and `default`. Keywords land on the
  scalar schema (or the array items for arrays of scalars).

## [0.1.3] - 2026-06-15

### Fixed
- Republish of 0.1.2.

## [0.1.2] - 2026-06-15

### Fixed
- Path parameters always take precedence over other param sources.
- `nullable` is emitted on optional params.

## [0.1.1] - 2026-06-15

### Changed
- Packaging and metadata fixes.

## [0.1.0] - 2026-06-14

### Added
- Initial release: native OpenAPI 3.0 document generation from Grape routes,
  `params do` blocks, `desc` options and `Grape::Entity` response classes.
  No grape-swagger and no Swagger 2.0 conversion step.

[Unreleased]: https://github.com/rodrigonbarreto/grape_openapi3/compare/v0.1.7...HEAD
[0.1.7]: https://github.com/rodrigonbarreto/grape_openapi3/compare/v0.1.6...v0.1.7
[0.1.6]: https://github.com/rodrigonbarreto/grape_openapi3/compare/v0.1.5...v0.1.6
[0.1.5]: https://github.com/rodrigonbarreto/grape_openapi3/compare/v0.1.3...v0.1.5
[0.1.4]: https://github.com/rodrigonbarreto/grape_openapi3/compare/v0.1.3...v0.1.5
[0.1.3]: https://github.com/rodrigonbarreto/grape_openapi3/compare/v0.1.2...v0.1.3
[0.1.2]: https://github.com/rodrigonbarreto/grape_openapi3/releases/tag/v0.1.2
[0.1.1]: https://github.com/rodrigonbarreto/grape_openapi3/releases/tag/v0.1.0
[0.1.0]: https://github.com/rodrigonbarreto/grape_openapi3/releases/tag/v0.1.0