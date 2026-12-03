module V1
  # Serves the OpenAPI 3.0 doc at /api/v1/openapi(.json), generated on each request
  # straight from the Grape routes — no static file, no rake step.
  #
  # Mounted inside V1::Base (`mount V1::OpenapiDoc`), so it inherits the
  # /api/v1 prefix. `hidden: true` keeps this route out of the generated doc.
  class OpenapiDoc < Grape::API
    desc "OpenAPI 3.0 document for the v1 API", hidden: true
    get "/openapi" do
      V1::OpenapiDocument.build(request.base_url)
    end
  end
end
