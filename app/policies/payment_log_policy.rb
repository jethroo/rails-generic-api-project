class PaymentLogPolicy < ApplicationPolicy
  def index? = client.scope?("payments:read")

  class Scope < ApplicationPolicy::Scope
    def resolve = scope.where(api_client_id: client.id)
  end
end
