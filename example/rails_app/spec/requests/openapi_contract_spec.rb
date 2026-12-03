require "rails_helper"

# Calls every endpoint for real and checks the response against the OpenAPI
# document GrapeOpenapi3 generates: status must be documented, and the body
# must match that status's schema exactly (no undocumented fields).
RSpec.describe "OpenAPI contract", type: :request do
  let!(:category) { Category.create!(name: "Peripherals") }
  let!(:product)  { Product.create!(name: "Mouse", price: 29.9, stock: 3, category: category, description: "Wireless") }
  let!(:orphan)   { Product.create!(name: "Cable", price: 5, stock: 0) } # no category, no description, out of stock

  FULL_PRODUCT = { name: "Keyboard", price: 49.5, stock: 7 }.freeze

  # method, path template, concrete path (evaluated in the example), body, expected status, label
  SCENARIOS = [
    # products — list
    ["get",    "/api/v1/products", -> { "/api/v1/products" }, nil, 200, "default page"],
    ["get",    "/api/v1/products", -> { "/api/v1/products?search=Mouse&active=true&sort=price&per_page=1" }, nil, 200, "filtered + sorted"],
    ["get",    "/api/v1/products", -> { "/api/v1/products?per_page=500" }, nil, 422, "per_page out of range"],
    ["get",    "/api/v1/products", -> { "/api/v1/products?sort=random" },  nil, 422, "unknown sort"],
    ["get",    "/api/v1/products", -> { "/api/v1/products?search=" },      nil, 422, "blank search"],
    # products — create
    ["post",   "/api/v1/products", -> { "/api/v1/products" }, FULL_PRODUCT.merge(category_id: nil), 201, "valid"],
    ["post",   "/api/v1/products", -> { "/api/v1/products" }, { price: 1 }, 422, "missing required params"],
    ["post",   "/api/v1/products", -> { "/api/v1/products" }, FULL_PRODUCT.merge(name: "K"), 422, "name too short"],
    ["post",   "/api/v1/products", -> { "/api/v1/products" }, FULL_PRODUCT.merge(category_id: 0), 422, "unknown category (ActiveRecord)"],
    # products — item
    ["get",    "/api/v1/products/{id}", -> { "/api/v1/products/#{product.id}" }, nil, 200, "with category"],
    ["get",    "/api/v1/products/{id}", -> { "/api/v1/products/#{orphan.id}" },  nil, 200, "null category/description"],
    ["get",    "/api/v1/products/{id}", -> { "/api/v1/products/0" },             nil, 404, "missing"],
    ["put",    "/api/v1/products/{id}", -> { "/api/v1/products/#{product.id}" }, FULL_PRODUCT, 200, "full replace"],
    ["put",    "/api/v1/products/{id}", -> { "/api/v1/products/#{product.id}" }, { stock: 1 }, 422, "partial body rejected"],
    ["put",    "/api/v1/products/{id}", -> { "/api/v1/products/0" },             FULL_PRODUCT, 404, "missing"],
    ["patch",  "/api/v1/products/{id}", -> { "/api/v1/products/#{product.id}" }, { stock: 99 }, 200, "partial update"],
    ["patch",  "/api/v1/products/{id}", -> { "/api/v1/products/#{product.id}" }, { stock: -1 }, 422, "negative stock"],
    ["patch",  "/api/v1/products/{id}", -> { "/api/v1/products/0" },             { stock: 1 },  404, "missing"],
    ["delete", "/api/v1/products/{id}", -> { "/api/v1/products/#{product.id}" }, nil, 204, "existing"],
    ["delete", "/api/v1/products/{id}", -> { "/api/v1/products/0" },             nil, 404, "missing"],
    # categories
    ["get",    "/api/v1/categories", -> { "/api/v1/categories" }, nil, 200, "with product counts"],
    ["get",    "/api/v1/categories/{id}/products", -> { "/api/v1/categories/#{category.id}/products" }, nil, 200, "existing"],
    ["get",    "/api/v1/categories/{id}/products", -> { "/api/v1/categories/0/products" }, nil, 404, "missing"],
  ].freeze

  SCENARIOS.each do |method, template, path, body, status, label|
    it "#{method.upcase} #{template} → #{status} (#{label})" do
      send(method, instance_exec(&path),
           params:  body&.to_json,
           headers: { "CONTENT_TYPE" => "application/json", "ACCEPT" => "application/json" })

      expect(response.status).to eq(status), "expected #{status}, got #{response.status}: #{response.body}"
      expect(response).to match_openapi_contract(method, template)
    end
  end

  it "has no documentation gaps (every field and param typed)" do
    expect { V1::OpenapiDocument.build("http://www.example.com", strict: true) }.not_to raise_error
  end

  it "has a scenario for every documented operation" do
    covered = SCENARIOS.map { |method, template, *| [method, template] }.uniq
    expect(OpenapiContract.operations - covered).to eq([])
  end

  it "serves the same document at /api/v1/openapi" do
    get "/api/v1/openapi"
    expect(JSON.parse(response.body)).to eq(JSON.parse(JSON.generate(V1::OpenapiDocument.build("http://www.example.com"))))
  end

  it "echoes the documented X-Request-Id header" do
    get "/api/v1/products", headers: { "X-Request-Id" => "trace-123" }
    expect(response.headers["X-Request-Id"]).to eq("trace-123")
  end

  it "only exposes products_count on GET /categories (conditional exposure)" do
    get "/api/v1/categories"
    expect(JSON.parse(response.body).first).to include("products_count" => 1)

    get "/api/v1/products/#{product.id}"
    expect(JSON.parse(response.body)["category"]).not_to have_key("products_count")
  end
end
