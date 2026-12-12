# Payments belong to the calling client: scopes decide what it may do, ownership decides which payments it may see.
class PaymentPolicy < ApplicationPolicy
  def index? = client.scope?("payments:read")
  def show? = index? && owned?
  def create? = client.scope?("payments:write")

  class Scope < ApplicationPolicy::Scope
    def resolve = scope.where(api_client_id: client.id)
  end

  private

  # `authorize Payment` (a class) only checks the scope; a record must also belong to the client.
  def owned? = !record.is_a?(Payment) || record.api_client_id == client.id
end
