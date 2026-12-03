# frozen_string_literal: true

require "grape"
require "grape-entity"

# Fixture API with one of every documentation gap strict mode must report.
module StrictEntities
  class Money; end # not a type the generator knows

  class GapEntity < Grape::Entity
    expose :id,       documentation: { type: Integer, required: true } # fine
    expose :untyped                                                     # no documentation at all
    expose :no_type,  documentation: { desc: "Has desc but no type" }
    expose :amount,   documentation: { type: Money }
    expose :label,    documentation: { type: "Labelish" }
    expose :list,     documentation: { type: [Money] }
    expose :owner,    using: "StrictEntities::DoesNotExist"
    expose :meta do
      expose :views, documentation: { type: Integer }                  # fine
      expose :source                                                    # nested gap
    end
  end
end

module StrictApp
  class API < Grape::API
    format :json

    resource :gaps do
      desc "Get gap", success: StrictEntities::GapEntity
      route_param :id do # untyped path param
        get { {} }
      end

      desc "No success schema"
      get("plain") { {} }

      desc "Create gap", success: { code: 201, message: "Created" } # 201 without body is fine
      params do
        requires :name                          # untyped
        requires :address, type: Hash do
          requires :street                      # untyped, nested
          requires :zip, type: String           # fine
        end
      end
      post { {} }
    end
  end
end
