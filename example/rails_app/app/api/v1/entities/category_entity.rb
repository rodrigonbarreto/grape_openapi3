module V1
  module Entities
    class CategoryEntity < Grape::Entity
      expose :id,   documentation: { type: Integer, desc: "Category ID",   required: true }
      expose :name, documentation: { type: String,  desc: "Category name", required: true }

      # Conditional exposure: only present when presented with `with_counts: true`
      # (GET /categories). The schema documents it but never marks it required.
      expose :products_count, if: { with_counts: true },
                              documentation: { type: Integer, desc: "Number of products (GET /categories only)",
                                               required: true, minimum: 0 } do |category, _|
        category.products.size
      end
    end
  end
end
