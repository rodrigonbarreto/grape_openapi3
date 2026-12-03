# frozen_string_literal: true

module GrapeOpenapi3
  module Builders
    # Builds an OpenAPI 3.0 operation object for one route.
    # Delegates parameter building to ParameterBuilder and
    # registers any Grape::Entity response classes with the EntityReader.
    class OperationBuilder
      def self.call(route_data, entity_reader, global_security: false, diagnostics: Diagnostics.new)
        new(route_data, entity_reader, global_security: global_security, diagnostics: diagnostics).call
      end

      def initialize(route_data, entity_reader, global_security: false, diagnostics: Diagnostics.new)
        @route           = route_data
        @entity_reader   = entity_reader
        @global_security = global_security
        @diagnostics     = diagnostics
      end

      def call
        param_result = ParameterBuilder.call(@route, diagnostics: @diagnostics)

        operation = {}
        operation["operationId"] = @route[:operation_id] || OperationIdBuilder.call(@route[:http_method], @route[:path])
        operation["summary"]     = @route[:summary]                    if @route[:summary]
        operation["description"] = @route[:detail]                     if @route[:detail]
        operation["tags"]        = @route[:tags]                       unless @route[:tags].empty?
        operation["deprecated"]  = true                                if @route[:deprecated]
        operation["security"]    = @route[:security]                   if @route[:security]
        operation["parameters"]  = param_result[:parameters]          unless param_result[:parameters].empty?
        operation["requestBody"] = param_result[:request_body]         if param_result[:request_body]
        operation["responses"]   = build_responses

        operation
      end

      private

      def build_responses
        responses = {}
        success_entries.each do |entity|
          code = success_code(entity)
          responses[code] = build_success_response(entity)
          report_missing_schema(code, responses[code])
        end

        @route[:failure_codes].each do |info|
          code = (info[:code] || info["code"]).to_s
          responses[code] = build_failure_response(info, code)
        end

        # Add 401 automatically when the API uses security and the route hasn't
        # disabled it (security: []) and 401 isn't already declared explicitly.
        if secured? && !responses.key?("401")
          responses["401"] = { "description" => "Unauthorized" }
        end

        responses
      end

      # A 200 almost always has a body; 201/202/204 without one are legitimate.
      def report_missing_schema(code, response)
        return unless code == "200" && !response.key?("content")

        @diagnostics.report("#{@route[:http_method].upcase} #{@route[:path]}", "200 response has no schema")
      end

      # `success:` is a single entity/hash, or an Array of hashes for several
      # success codes: [{ code: 200, model: X }, { code: 202, message: "Queued" }]
      def success_entries
        entity = @route[:success_entity]
        entity.is_a?(Array) && !entity.empty? ? entity : [entity]
      end

      def success_code(entity)
        return "204" if entity.nil? && @route[:http_method] == "delete"

        # Explicit code in success hash always wins
        if entity.is_a?(Hash)
          code = entity[:code] || entity["code"]
          return code.to_s if code
        end

        return "201" if @route[:http_method] == "post"
        "200"
      end

      # A route is secured when global security is active and the route hasn't
      # explicitly disabled it with `security: []`.
      def secured?
        route_security = @route[:security]
        return false unless @global_security
        return false if route_security.is_a?(Array) && route_security.empty?
        true
      end

      def build_success_response(entity)
        return { "description" => "No Content" } if entity.nil? && @route[:http_method] == "delete"
        return { "description" => "Success" } unless entity

        # Unpack hash form: { code: 201, message: "Created", model: ProductEntity, schema: {...} }
        description, entity_class, inline_schema = unpack_success(entity)
        is_array = @route[:is_array] || (entity.is_a?(Hash) && (entity[:is_array] || entity["is_array"])) || false
        build_response(description, entity_class, inline_schema, is_array: is_array)
      end

      # A failure entry may carry a typed body, e.g.
      #   failure: [{ code: 422, message: "Validation error", model: ErrorEntity }]
      #   failure: [{ code: 404, message: "Not found", schema: { ... } }]
      # Without :model/:schema it stays a bare { "description" => message }.
      # Without a message the description falls back to the HTTP reason phrase.
      def build_failure_response(info, code)
        message       = (info[:message] || info["message"]).to_s
        message       = reason_phrase(code) if message.strip.empty?
        model         = info[:model]   || info["model"]
        inline_schema = info[:schema]  || info["schema"]
        is_array      = info[:is_array] || info["is_array"] || false

        build_response(message, (model if model.is_a?(Class)), inline_schema, is_array: is_array)
      end

      # OpenAPI requires a non-empty description on every response.
      def reason_phrase(code)
        phrase = Rack::Utils::HTTP_STATUS_CODES[code.to_i] if defined?(Rack::Utils::HTTP_STATUS_CODES)
        phrase || "Response #{code}"
      end

      # Shared builder for success and failure responses.
      def build_response(description, entity_class, inline_schema, is_array:)
        media = @route[:produces].first || "application/json"

        if inline_schema
          return { "description" => description, "content" => { media => { "schema" => inline_schema } } }
        end

        return { "description" => description } unless entity_class

        schema_name = @entity_reader.register(entity_class)
        return { "description" => description } unless schema_name

        ref    = { "$ref" => "#/components/schemas/#{schema_name}" }
        schema = is_array ? { "type" => "array", "items" => ref } : ref

        { "description" => description, "content" => { media => { "schema" => schema } } }
      end

      # Returns [description_string, entity_class_or_nil, inline_schema_or_nil].
      # Accepts the bare-class form, the hash form with :model, and the hash form with :schema.
      def unpack_success(entity)
        if entity.is_a?(Class)
          return ["Success", entity, nil]
        end

        return ["Success", nil, nil] unless entity.is_a?(Hash)

        message       = entity[:message] || entity["message"] || "Success"
        model         = entity[:model]   || entity["model"]
        inline_schema = entity[:schema]  || entity["schema"]
        klass         = model.is_a?(Class) ? model : nil
        [message, klass, inline_schema]
      end
    end
  end
end
