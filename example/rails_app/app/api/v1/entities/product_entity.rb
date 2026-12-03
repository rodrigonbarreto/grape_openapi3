module V1
  module Entities
    class ProductEntity < Grape::Entity
      expose :id,          documentation: { type: Integer, desc: "Product ID", required: true, example: 42 }
      expose :name,        documentation: { type: String,  desc: "Product name", required: true,
                                            min_length: 2, max_length: 100, example: "Wireless Mouse" }
      expose :description, documentation: { type: String,  desc: "Full description", required: true, nullable: true }

      # price is a DB decimal; BigDecimal serializes as a JSON string ("29.9"),
      # so convert to keep the documented number type.
      expose :price,       documentation: { type: Float, desc: "Price in USD", required: true, minimum: 0, example: 29.9 } do |product, _|
        product.price.to_f
      end

      expose :stock,       documentation: { type: Integer, desc: "Units in stock", required: true, minimum: 0 }

      # Computed field — documented like any other exposure.
      expose :in_stock,    documentation: { type: :boolean, desc: "Whether at least one unit is in stock", required: true } do |product, _|
        product.stock.positive?
      end

      # belongs_to :category → $ref to CategoryEntity; null when unassigned
      # (rendered as anyOf [$ref, null] so strict validators accept null).
      expose :category,    using: CategoryEntity,
                           documentation: { desc: "Product category", required: true, nullable: true }

      expose :active,      documentation: { type: :boolean, desc: "Whether the product is active", required: true }

      # Block exposure → inline nested object in the schema.
      expose :links, documentation: { desc: "Related resources", required: true } do
        expose :self, documentation: { type: String, format: "uri-reference", desc: "This product", required: true, read_only: true } do |product, _|
          "/api/v1/products/#{product.id}"
        end
      end

      expose :created_at,  documentation: { type: DateTime, desc: "Creation timestamp",    required: true, read_only: true }
      expose :updated_at,  documentation: { type: DateTime, desc: "Last update timestamp", required: true, read_only: true }
    end
  end
end
