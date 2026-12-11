class ApiClientPolicy < ApplicationPolicy
  # A client may always read itself.
  def show? = record == client
end
