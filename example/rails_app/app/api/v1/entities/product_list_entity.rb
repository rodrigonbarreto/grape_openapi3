module V1
  module Entities
    class ProductListEntity < Grape::Entity
      expose :data,     using: ProductEntity,
                        documentation: { is_array: true, desc: "Products", required: true }
      expose :total,    documentation: { type: Integer, desc: "Total number of records", required: true, minimum: 0 }
      expose :page,     documentation: { type: Integer, desc: "Current page", required: true, minimum: 1 }
      expose :per_page, documentation: { type: Integer, desc: "Items per page", required: true, values: 1..100 }
      expose :pages,    documentation: { type: Integer, desc: "Total pages", required: true, minimum: 0 }
    end
  end
end
