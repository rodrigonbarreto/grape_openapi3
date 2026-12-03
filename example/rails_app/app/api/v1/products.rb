module V1
  class Products < Grape::API
    PAGE_SIZE   = 20
    # Grape requires range bounds of the param's own type for BigDecimal.
    PRICE_RANGE = (BigDecimal("0")..)
    SORTS = {
      "name"   => { name: :asc },
      "price"  => { price: :asc },
      "newest" => { created_at: :desc },
    }.freeze

    # Rails' RequestId middleware reads this header, tags the logs with it and
    # echoes it back — so it is documented on every product endpoint.
    REQUEST_ID_HEADER = {
      "X-Request-Id" => { description: "Optional client trace id; echoed back and used to tag the logs" },
    }.freeze

    helpers do
      def paginate(scope)
        page  = params[:page]
        per   = params[:per_page]
        total = scope.count
        [scope.offset((page - 1) * per).limit(per), total, page, per, (total.to_f / per).ceil]
      end

      def find_product!
        Product.find(params[:id])
      rescue ActiveRecord::RecordNotFound
        error!({ error: "Product not found" }, 404)
      end

      # Only the attributes the client actually sent (PATCH semantics).
      def product_attributes
        declared(params, include_missing: false).except(:id)
      end

      def save_and_present(product)
        if product.save
          present product, with: Entities::ProductEntity
        else
          error!({ errors: product.errors.full_messages }, 422)
        end
      end
    end

    resource :products do
      desc "List products", {
        success: { code: 200, model: Entities::ProductListEntity, message: "Paginated list of products" },
        failure: [{ code: 422, message: "Invalid query parameters", model: Entities::ValidationErrorEntity }],
        detail:  "Paginated, filterable and sortable list of products.",
        headers: REQUEST_ID_HEADER,
        tags:    ["products"],
      }
      params do
        optional :page,        type: Integer, default: 1,         values: (1..),  desc: "Page number"
        optional :per_page,    type: Integer, default: PAGE_SIZE, values: 1..100, desc: "Items per page"
        optional :search,      type: String,  length: { max: 100 }, allow_blank: false,
                               desc: "Filter by name or description"
        optional :category_id, type: Integer, desc: "Filter by category ID"
        optional :active,      type: Grape::API::Boolean, desc: "Filter by active status"
        optional :sort,        type: String,  default: "newest", values: SORTS.keys, desc: "Sort order"
      end
      get do
        scope = Product.includes(:category).order(SORTS.fetch(params[:sort]))
        scope = scope.search(params[:search])
        scope = scope.by_category(params[:category_id])
        scope = scope.where(active: params[:active]) unless params[:active].nil?

        records, total, page, per_page, pages = paginate(scope)

        present(
          { data: records, total: total, page: page, per_page: per_page, pages: pages },
          with: Entities::ProductListEntity
        )
      end

      desc "Create a product", {
        success: { code: 201, model: Entities::ProductEntity, message: "Product created" },
        failure: [{ code: 422, message: "Validation error", model: Entities::ValidationErrorEntity }],
        detail:  "Name, price and stock are required.",
        headers: REQUEST_ID_HEADER,
        tags:    ["products"],
      }
      params do
        requires :name,        type: String,     length: { min: 2, max: 100 }, desc: "Product name"
        requires :price,       type: BigDecimal, values: PRICE_RANGE, desc: "Price in USD"
        requires :stock,       type: Integer,    values: (0..), desc: "Initial stock quantity"
        optional :description, type: String,     length: { max: 2000 }, desc: "Full description"
        optional :category_id, type: Integer,    desc: "Category ID"
        optional :active,      type: Grape::API::Boolean, default: true, desc: "Active status"
      end
      post do
        save_and_present Product.new(product_attributes)
      end

      route_param :id, type: Integer, desc: "Product ID" do
        desc "Get a product", {
          success: { code: 200, model: Entities::ProductEntity, message: "Product found" },
          failure: [{ code: 404, message: "Product not found", model: Entities::ErrorEntity }],
          headers: REQUEST_ID_HEADER,
          tags:    ["products"],
        }
        get do
          present find_product!, with: Entities::ProductEntity
        end

        desc "Replace a product", {
          success: { code: 200, model: Entities::ProductEntity, message: "Product replaced" },
          failure: [
            { code: 404, message: "Product not found", model: Entities::ErrorEntity },
            { code: 422, message: "Validation error",  model: Entities::ValidationErrorEntity },
          ],
          detail:  "Full replacement: name, price and stock are required.",
          headers: REQUEST_ID_HEADER,
          tags:    ["products"],
        }
        params do
          requires :name,        type: String,     length: { min: 2, max: 100 }, desc: "Product name"
          requires :price,       type: BigDecimal, values: PRICE_RANGE, desc: "Price in USD"
          requires :stock,       type: Integer,    values: (0..), desc: "Stock quantity"
          optional :description, type: String,     length: { max: 2000 }, desc: "Full description"
          optional :category_id, type: Integer,    desc: "Category ID"
          optional :active,      type: Grape::API::Boolean, desc: "Active status"
        end
        put do
          product = find_product!
          product.assign_attributes(description: nil, category_id: nil) # replace, not merge
          product.assign_attributes(product_attributes)
          save_and_present product
        end

        # Same path as PUT → gets its own operationId (patchProduct).
        desc "Update a product partially", {
          success: { code: 200, model: Entities::ProductEntity, message: "Product updated" },
          failure: [
            { code: 404, message: "Product not found", model: Entities::ErrorEntity },
            { code: 422, message: "Validation error",  model: Entities::ValidationErrorEntity },
          ],
          detail:  "Only the provided fields are changed.",
          headers: REQUEST_ID_HEADER,
          tags:    ["products"],
        }
        params do
          optional :name,        type: String,     length: { min: 2, max: 100 }, desc: "Product name"
          optional :price,       type: BigDecimal, values: PRICE_RANGE, desc: "Price in USD"
          optional :stock,       type: Integer,    values: (0..), desc: "Stock quantity"
          optional :description, type: String,     length: { max: 2000 }, desc: "Full description"
          optional :category_id, type: Integer,    desc: "Category ID"
          optional :active,      type: Grape::API::Boolean, desc: "Active status"
        end
        patch do
          product = find_product!
          product.assign_attributes(product_attributes)
          save_and_present product
        end

        desc "Delete a product", {
          failure: [{ code: 404, message: "Product not found", model: Entities::ErrorEntity }],
          detail:  "Permanently deletes a product. This action cannot be undone.",
          headers: REQUEST_ID_HEADER,
          tags:    ["products"],
        }
        delete do
          find_product!.destroy!
          body false
        end
      end
    end
  end
end
