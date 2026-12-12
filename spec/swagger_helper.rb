# frozen_string_literal: true

require 'rails_helper'

RSpec.configure do |config|
  # Specify a root folder where Swagger JSON files are generated
  # NOTE: If you're using the rswag-api to serve API descriptions, you'll need
  # to ensure that it's configured to serve Swagger from the same folder
  config.openapi_root = Rails.root.join('swagger').to_s

  # Define one or more Swagger documents and provide global metadata for each one
  # When you run the 'rswag:specs:swaggerize' rake task, the complete Swagger will
  # be generated at the provided relative path under openapi_root
  # By default, the operations defined in spec files are added to the first
  # document below. You can override this behavior by adding a openapi_spec tag to the
  # the root example_group in your specs, e.g. describe '...', openapi_spec: 'v2/swagger.json'
  config.openapi_specs = {
    'v1/swagger.yaml' => {
      openapi: '3.0.1',
      info: {
        title: 'Rails Generic API v1',
        version: 'v1'
      },
      paths: {},
      # Secure by default: every operation requires a bearer token unless it declares `security: []`
      # (public operations, e.g. the operational endpoints). See docs/api_conventions.md.
      security: [ { bearerAuth: [] } ],
      components: {
        securitySchemes: {
          bearerAuth: { type: :http, scheme: :bearer }
        },
        headers: {
          retry_after: {
            description: 'Seconds to wait before retrying (length of the rate-limit window)',
            schema: { type: :integer }
          }
        },
        schemas: {
          error: {
            type: :object,
            required: %w[error],
            properties: {
              error: {
                type: :object,
                required: %w[code message],
                properties: {
                  code: { type: :string, description: 'Stable machine-readable error code' },
                  message: { type: :string, description: 'Human-readable, may change' },
                  details: {
                    type: :array,
                    items: {
                      type: :object,
                      properties: { field: { type: :string }, message: { type: :string } }
                    }
                  }
                }
              }
            }
          },
          health: {
            type: :object,
            required: %w[status checks],
            properties: {
              status: { type: :string, enum: %w[ok unavailable] },
              checks: {
                type: :object,
                required: %w[database redis],
                properties: {
                  database: { type: :string, enum: %w[ok error] },
                  redis: { type: :string, enum: %w[ok error] }
                }
              }
            }
          }
        }
      },
      servers: [
        {
          url: 'https://{defaultHost}',
          variables: {
            defaultHost: {
              default: 'www.example.com'
            }
          }
        }
      ]
    }
  }

  # Specify the format of the output Swagger file when running 'rswag:specs:swaggerize'.
  # The openapi_specs configuration option has the filename including format in
  # the key, this may want to be changed to avoid putting yaml in json files.
  # Defaults to json. Accepts ':json' and ':yaml'.
  config.openapi_format = :yaml
end
