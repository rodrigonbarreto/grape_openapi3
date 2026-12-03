# frozen_string_literal: true

require "grape"
require "grape-entity"

# Fixture API covering every response shape and entity feature the generator
# must handle. Used by the validity and response-contract specs.
module ContractEntities
  class TagEntity < Grape::Entity
    expose :label, documentation: { type: String, desc: "Tag label", required: true }
    expose :color, documentation: { type: String, desc: "Tag color" }
  end

  class AuditEntity < Grape::Entity
    expose :created_by, documentation: { type: String, desc: "Author", required: true }
    expose :created_at, documentation: { type: DateTime, desc: "Creation time", required: true }
  end

  class BaseEntity < Grape::Entity
    expose :id, documentation: { type: Integer, desc: "ID", required: true }
  end

  # Inherits :id from BaseEntity.
  class ArticleEntity < BaseEntity
    expose :title, documentation: { type: String, desc: "Title", required: true }

    # Block (nesting) exposure → inline object schema
    expose :stats, documentation: { desc: "Engagement stats", required: true } do
      expose :views,  documentation: { type: Integer, desc: "View count", required: true }
      expose :rating, documentation: { type: Float,   desc: "Average rating" }
      expose :breakdown, documentation: { desc: "Per-channel breakdown" } do
        expose :web,    documentation: { type: Integer, required: true }
        expose :mobile, documentation: { type: Integer }
      end
    end

    # merge: true → AuditEntity fields flattened into ArticleEntity
    expose :audit, using: AuditEntity, merge: true

    # merge: true on a block → children flattened into ArticleEntity
    expose :flags, merge: true do
      expose :pinned, documentation: { type: :boolean, desc: "Pinned to top", required: true }
    end

    # Conditional exposure may be absent → never required
    expose :internal_notes, if: ->(_, opts) { opts[:admin] },
                            documentation: { type: String, desc: "Admin-only notes", required: true }

    expose :tags, using: TagEntity, documentation: { is_array: true, desc: "Tags", required: true }
  end

  # Value constraints and non-trivial types in entity documentation.
  class MetricEntity < Grape::Entity
    expose :priority,  documentation: { type: Integer, desc: "Priority", values: 1..5 }
    expose :ratio,     documentation: { type: Float, desc: "Ratio", values: (0.0..) }
    expose :levels,    documentation: { type: [Integer], desc: "Levels", values: 1..3 }
    expose :kind,      documentation: { type: String, desc: "Kind", values: -> { %w[daily weekly] } }
    expose :reference, documentation: { type: [Integer, String], desc: "Numeric id or slug" }
    expose :payload,   documentation: { type: JSON, desc: "Arbitrary JSON" }

    # String / array / annotation keywords
    expose :slug,   documentation: { type: String, min_length: 3, max_length: 40, pattern: /\A[a-z0-9-]+\z/ }
    expose :labels, documentation: { type: [String], min_items: 1, max_items: 5, unique_items: true, max_length: 20 }
    expose :token,  documentation: { type: String, read_only: true, deprecated: true }
    expose :secret, documentation: { type: String, write_only: true }
    expose :step,   documentation: { type: Float, multipleOf: 0.5 } # camelCase accepted too
    expose :tag,    using: "ContractEntities::TagEntity", documentation: { read_only: true }
  end

  class ErrorEntity < Grape::Entity
    expose :error, documentation: { type: String, desc: "Error message", required: true }
  end
end

module ContractApp
  # Mounted API — validator constraints must be read through mounts too.
  class Accounts < Grape::API
    resource :accounts do
      desc "Create account", success: { code: 201, message: "Created" }
      params do
        requires :address, type: Hash do
          requires :zip, type: String, regexp: /\A\d{5}\z/
        end
      end
      post { {} }
    end
  end

  class API < Grape::API
    format :json
    mount Accounts

    resource :articles do
      desc "List articles", success: ContractEntities::ArticleEntity, is_array: true
      get { [] }

      desc "Create article", {
        success: ContractEntities::ArticleEntity,
        failure: [
          { code: 422, message: "Validation failed", model: ContractEntities::ErrorEntity },
          [409],                          # array form, no message
          { code: 400 },                  # hash form, no message
        ],
      }
      params { requires :title, type: String }
      post { {} }

      desc "Import articles", {
        # several success responses
        success: [
          { code: 200, model: ContractEntities::ArticleEntity, message: "Imported synchronously" },
          { code: 202, message: "Import queued" },
        ],
      }
      post("import") { {} }

      desc "Search articles", {
        success:  ContractEntities::MetricEntity,
        headers:  {
          "X-Tenant"     => { description: "Tenant slug", required: true },
          "X-Request-Id" => { description: "Trace id" },
        },
      }
      params do
        optional :limit,     type: Integer, values: 1..100
        optional :min_score, type: Float,   values: (0.5..)
        optional :max_age,   type: Integer, values: (..30)
        optional :page,      type: Integer, values: { value: 1..50, message: "page out of range" }
        optional :code,      type: String,  values: ->(v) { v.size < 3 } # validator proc → no enum
        optional :sort,      type: String,  values: -> { %w[newest oldest] } # lazy list → enum
        optional :statuses,  type: Array[String], values: %w[draft published]
        optional :ref,       types: [Integer, String]
        optional :slug,      type: String, regexp: /\A[a-z-]+\z/
        optional :handle,    type: String, regexp: { value: /^@\w+$/, message: "must start with @" }
        optional :name,      type: String, length: { min: 2, max: 50 }
        optional :zip,       type: String, length: { is: 5 }
        optional :labels,    type: Array[String], length: { max: 5 }, regexp: /^[a-z]+$/
        optional :q,         type: String, allow_blank: false
        optional :pin,       type: String, documentation: { min_length: 4, deprecated: true }
      end
      get("search") { {} }

      desc "Bulk import", success: { code: 202, message: "Accepted" }
      params do
        requires :payload, type: JSON, desc: "Single JSON object"
        optional :items,   type: Array[JSON], desc: "List of JSON objects"
      end
      post("bulk") { {} }

      route_param :id, type: Integer do
        desc "Get article", success: ContractEntities::ArticleEntity,
                            failure: [{ code: 404, message: "Not found", model: ContractEntities::ErrorEntity }]
        get { {} }

        desc "Replace article", success: ContractEntities::ArticleEntity
        params { requires :title, type: String }
        put { {} }

        # Same path as PUT → must get a distinct operationId
        desc "Patch article", success: ContractEntities::ArticleEntity
        params { optional :title, type: String }
        patch { {} }

        desc "Delete article"
        delete { body false }

        desc "Archive article", success: { code: 200, model: ContractEntities::ArticleEntity }
        delete("archive") { {} }

        desc "Publish article", nickname: "publishArticleNow", success: ContractEntities::ArticleEntity
        post("publish") { {} }
      end
    end
  end
end
