# frozen_string_literal: true

require "grape"
require_relative "entities"

# Every route/params/response feature grape_openapi3 understands.
# Run `bundle exec ruby example/generate.rb` and read example/openapi.json
# side by side with this file.
module ProductsAPI
  class API < Grape::API
    format :json

    TENANT_HEADER = {
      "X-Tenant-Id" => { description: "Tenant the request acts on", required: true },
    }.freeze

    resource :products do
      desc "List all products", {
        success: { code: 200, model: Entities::ProductListEntity, message: "Paginated products" },
        failure: [{ code: 422, message: "Invalid query", model: Entities::ValidationErrorEntity }],
        detail:  "Paginated list with filters. Query params show value ranges, enums and patterns.",
        headers: TENANT_HEADER, # → `in: header` parameter
        tags:    ["products"],
      }
      params do
        optional :page,     type: Integer, default: 1,  values: (1..),  desc: "Page number"      # → minimum: 1
        optional :per_page, type: Integer, default: 20, values: 1..100, desc: "Items per page"   # → minimum/maximum
        optional :search,   type: String,  length: { min: 2, max: 50 }, allow_blank: false,
                            desc: "Search by name or description"                                 # → minLength/maxLength
        optional :sku,      type: String,  regexp: /\A[A-Z]{3}-\d{4}\z/, desc: "Exact SKU"         # → pattern
        optional :status,   type: Array[String], values: %w[draft published archived],
                            desc: "Any of these statuses"                                         # → enum on items
        optional :sort,     type: Symbol, values: -> { %i[name price newest] }, default: :newest,
                            desc: "Sort order"                                                    # lazy list → enum
        optional :active,   type: Grape::API::Boolean, desc: "Filter by active status"
      end
      get do
        # The `meta` block exposure reads total/page from this same (flat) object
        # and renders { data: [...], meta: { total:, page: } }.
        present({ data: [], total: 0, page: 1 }, with: Entities::ProductListEntity)
      end

      desc "Create a product", {
        success: Entities::ProductEntity, # POST → 201 automatically
        failure: [
          { code: 422, message: "Validation error", model: Entities::ValidationErrorEntity },
          [409], # message-less failure → description "Conflict"
        ],
        headers: TENANT_HEADER,
        tags:    ["products"],
      }
      params do
        requires :name,        type: String,  length: { min: 2, max: 100 }, desc: "Product name"
        requires :sku,         type: String,  regexp: /\A[A-Z]{3}-\d{4}\z/, desc: "Stock keeping unit"
        requires :price,       type: Float,   values: (0.0..), desc: "Price in USD"
        requires :stock,       type: Integer, values: (0..),   desc: "Initial stock quantity"
        optional :description, type: String,  desc: "Product description"
        optional :category_id, type: Integer, desc: "Category ID"
        optional :tags,        type: Array[String], length: { max: 10 }, desc: "Tag list"     # → maxItems
        optional :external_ref, types: [Integer, String], desc: "Legacy id or slug"         # → oneOf
        optional :attributes,  type: JSON, desc: "Free-form attributes"                     # → object | array

        # Nested object param → nested object schema
        requires :dimensions, type: Hash, desc: "Physical dimensions" do
          requires :width,  type: Float, desc: "Width in cm"
          requires :height, type: Float, desc: "Height in cm"
          optional :depth,  type: Float, desc: "Depth in cm"
        end

        # Nested array-of-objects param → array of object schemas
        optional :variants, type: Array, desc: "Product variants" do
          requires :sku,   type: String,  regexp: /\A[A-Z]{3}-\d{4}\z/, desc: "Variant SKU"
          optional :color, type: String,  desc: "Color"
          optional :stock, type: Integer, values: (0..), desc: "Variant stock"
        end
      end
      post do
        {}
      end

      desc "Import products", {
        # Several success responses, each with its own body
        success: [
          { code: 200, model: Entities::ProductEntity, is_array: true, message: "Imported synchronously (small files)" },
          { code: 202, model: Entities::ImportJobEntity, message: "Import queued (large files)" },
        ],
        failure: [{ code: 422, message: "Invalid file", model: Entities::ValidationErrorEntity }],
        headers: TENANT_HEADER,
        tags:    ["products"],
      }
      params do
        requires :file, type: File, desc: "CSV file (multipart upload)" # → multipart/form-data
      end
      post "import" do
        []
      end

      route_param :id, type: Integer, desc: "Product ID" do
        desc "Get a product", {
          success: Entities::ProductEntity,
          failure: [{ code: 404, message: "Product not found", model: Entities::ErrorEntity }],
          tags:    ["products"],
        }
        get do
          {}
        end

        desc "Replace a product", {
          success: Entities::ProductEntity,
          failure: [
            { code: 404, message: "Product not found", model: Entities::ErrorEntity },
            { code: 422, message: "Validation error",  model: Entities::ValidationErrorEntity },
          ],
          tags: ["products"],
        }
        params do
          requires :name,  type: String,  length: { min: 2, max: 100 }, desc: "Product name"
          requires :price, type: Float,   values: (0.0..), desc: "Price in USD"
          requires :stock, type: Integer, values: (0..),   desc: "Stock quantity"
        end
        put do # → updateProduct
          {}
        end

        desc "Update a product partially", {
          success: Entities::ProductEntity,
          failure: [
            { code: 404, message: "Product not found", model: Entities::ErrorEntity },
            { code: 422, message: "Validation error",  model: Entities::ValidationErrorEntity },
          ],
          tags: ["products"],
        }
        params do
          optional :name,  type: String,  length: { min: 2, max: 100 }, desc: "Product name"
          optional :price, type: Float,   values: (0.0..), desc: "Price in USD"
          optional :stock, type: Integer, values: (0..),   desc: "Stock quantity"
        end
        patch do # same path as PUT → patchProduct (operationIds stay unique)
          {}
        end

        desc "Delete a product", {
          failure: [{ code: 404, message: "Product not found", model: Entities::ErrorEntity }],
          tags:    ["products"],
        }
        delete do # no success entity → 204 No Content
          body false
        end

        desc "Upload product image", {
          success: { code: 201, model: Entities::MessageEntity, message: "Image stored" },
          failure: [
            { code: 404, message: "Product not found", model: Entities::ErrorEntity },
            { code: 422, message: "Invalid file",      model: Entities::ValidationErrorEntity },
          ],
          tags: ["products"],
        }
        params do
          requires :image, type: File, desc: "Product image (JPG/PNG, max 5MB)"
        end
        post "image" do
          {}
        end

        desc "Publish a product", {
          nickname: "publishProduct", # explicit operationId (default would be createProductPublish)
          success:  { code: 200, model: Entities::ProductEntity, message: "Product published" },
          failure:  [{ code: 404, message: "Product not found", model: Entities::ErrorEntity }],
          tags:     ["products"],
        }
        post "publish" do
          {}
        end
      end
    end

    # Reports use a DIFFERENT CategoryEntity (same short name, different module).
    # The generator names the two schemas distinctly — no silent overwrite.
    resource :reports do
      desc "Category sales report", {
        success:  Reports::CategoryEntity,
        is_array: true,
        tags:     ["reports"],
      }
      params do
        requires :from, type: Date, desc: "Start date (inclusive)"
        requires :to,   type: Date, desc: "End date (inclusive)"
      end
      get "categories" do
        []
      end
    end

    # Public endpoint: `security: []` opts out of the global Bearer auth,
    # so no 401 is added.
    desc "Health check", {
      nickname: "healthCheck", # the derived id would read "listHealth"
      success:  { code: 200, model: Entities::MessageEntity, message: "Service is up" },
      security: [],
      tags:     ["system"],
    }
    get "health" do
      { message: "ok" }
    end
  end
end
