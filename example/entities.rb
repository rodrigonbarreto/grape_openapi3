# frozen_string_literal: true

require "grape-entity"

# Every entity feature grape_openapi3 understands, in one small domain.
# Run `bundle exec ruby example/generate.rb` and read example/openapi.json
# side by side with this file.
module ProductsAPI
  module Entities
    # Shared fields — subclasses inherit them (ProductEntity, SupplierEntity).
    class BaseEntity < Grape::Entity
      expose :id, documentation: { type: Integer, desc: "Unique ID", required: true, read_only: true, example: 42 }
    end

    class CategoryEntity < BaseEntity
      expose :name, documentation: { type: String, desc: "Category name", required: true }
    end

    class SupplierEntity < BaseEntity
      expose :name,  documentation: { type: String, desc: "Supplier name", required: true }
      expose :email, documentation: { type: String, desc: "Contact email", format: "email", nullable: true }
    end

    # Merged into ProductEntity with `merge: true` — its fields are flattened
    # into the parent, and it gets no schema of its own.
    class AuditEntity < Grape::Entity
      expose :created_at, documentation: { type: DateTime, desc: "Creation time",    required: true, read_only: true }
      expose :updated_at, documentation: { type: DateTime, desc: "Last update time", required: true, read_only: true }
    end

    class ProductEntity < BaseEntity
      # String keywords: length, pattern (Ruby Regexp → ECMA), example
      expose :name, documentation: { type: String, desc: "Product name", required: true,
                                     min_length: 2, max_length: 100, example: "Wireless Mouse" }
      expose :sku,  documentation: { type: String, desc: "Stock keeping unit", required: true,
                                     pattern: /\A[A-Z]{3}-\d{4}\z/, example: "MOU-0042" }
      expose :description, documentation: { type: String, desc: "Product description", nullable: true }

      # Numeric keywords: minimum, multipleOf; values: Range → minimum/maximum
      expose :price,  documentation: { type: Float,   desc: "Price in USD", required: true, minimum: 0, multiple_of: 0.01 }
      expose :stock,  documentation: { type: Integer, desc: "Units in stock", required: true, values: (0..) }
      expose :rating, documentation: { type: Float,   desc: "Average rating", values: 1.0..5.0, nullable: true }

      # values: as a list → enum, with a default
      expose :status, documentation: { type: String, desc: "Publication status", required: true,
                                       values: %w[draft published archived], default: "draft" }

      # Array keywords: item count and uniqueness on the array, string keywords on its items
      expose :tags, documentation: { type: [String], desc: "Tag list", min_items: 0, max_items: 10,
                                     unique_items: true, max_length: 30 }

      # Variant type → oneOf; JSON → object or array of objects
      expose :external_ref, documentation: { type: [Integer, String], desc: "Numeric id or slug in the legacy system" }
      expose :attributes,   documentation: { type: JSON, desc: "Free-form attributes" }

      # Annotations
      expose :legacy_code, documentation: { type: String, desc: "Use sku instead", deprecated: true }

      # Nested entities: nullable $ref → anyOf [$ref, null]; plain $ref otherwise
      expose :category, using: CategoryEntity, documentation: { desc: "Product category", required: true, nullable: true }
      expose :supplier, using: SupplierEntity, documentation: { desc: "Product supplier", read_only: true }

      # Block exposure → inline object (with its own required list)
      expose :dimensions, documentation: { desc: "Physical dimensions in cm", required: true } do
        expose :width,  documentation: { type: Float, required: true, minimum: 0 }
        expose :height, documentation: { type: Float, required: true, minimum: 0 }
        expose :depth,  documentation: { type: Float, minimum: 0 }
      end

      # merge: true → AuditEntity's fields land directly on ProductEntity
      expose :audit, using: AuditEntity, merge: true

      # Conditional exposure → documented, never required
      expose :cost_price, if: ->(_, opts) { opts[:admin] },
                          documentation: { type: Float, desc: "Purchase cost (admins only)", required: true }
    end

    class ProductListEntity < Grape::Entity
      expose :data,  using: ProductEntity, documentation: { is_array: true, desc: "Products", required: true }
      expose :meta, documentation: { desc: "Pagination", required: true } do
        expose :total, documentation: { type: Integer, desc: "Total count",  required: true, minimum: 0 }
        expose :page,  documentation: { type: Integer, desc: "Current page", required: true, minimum: 1 }
      end
    end

    class MessageEntity < Grape::Entity
      expose :message, documentation: { type: String, desc: "Response message", required: true }
    end

    class ErrorEntity < Grape::Entity
      expose :error, documentation: { type: String, desc: "Error message", required: true }
    end

    class ValidationErrorEntity < Grape::Entity
      expose :errors, documentation: { type: [String], desc: "Validation messages", required: true, min_items: 1 }
    end

    class ImportJobEntity < Grape::Entity
      expose :job_id, documentation: { type: String, desc: "Background job id", required: true, format: "uuid" }
      expose :status, documentation: { type: String, desc: "Job status", required: true, values: %w[queued running] }
    end
  end

  # A second module containing an entity with the SAME short name "CategoryEntity".
  # The two become "Entities_CategoryEntity" and "Reports_CategoryEntity" in
  # components/schemas instead of one silently overwriting the other.
  module Reports
    class CategoryEntity < Grape::Entity
      expose :name,          documentation: { type: String,  desc: "Category name",        required: true }
      expose :product_count, documentation: { type: Integer, desc: "Products in category", required: true }
      expose :revenue,       documentation: { type: Float,   desc: "Total revenue",        required: true }
    end
  end
end
