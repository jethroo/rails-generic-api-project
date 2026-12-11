module Api
  module V1
    # Lets a service check which identity and scopes its credential resolves to.
    class MeController < ApplicationController
      def show
        authorize current_api_client, policy_class: ApiClientPolicy

        render json: { id: current_api_client.id.to_s, name: current_api_client.name,
                       scopes: current_api_client.scopes }
      end
    end
  end
end
