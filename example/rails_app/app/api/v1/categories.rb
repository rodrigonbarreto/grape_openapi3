module V1
  class Categories < Grape::API
    resource :categories do
      desc "List categories", {
        success:  { code: 200, model: Entities::CategoryEntity, message: "All categories, with product counts" },
        is_array: true,
        tags:     ["categories"],
      }
      get do
        present Category.includes(:products).order(:name), with: Entities::CategoryEntity, with_counts: true
      end

      route_param :id, type: Integer, desc: "Category ID" do
        desc "List a category's products", {
          success:  { code: 200, model: Entities::ProductEntity, message: "Products in the category" },
          is_array: true,
          failure:  [{ code: 404, message: "Category not found", model: Entities::ErrorEntity }],
          tags:     ["categories"],
        }
        get "products" do
          category = Category.find_by(id: params[:id]) || error!({ error: "Category not found" }, 404)
          present category.products.includes(:category).order(:name), with: Entities::ProductEntity
        end
      end
    end
  end
end
