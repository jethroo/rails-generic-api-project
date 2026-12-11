# Deny by default. Subclasses opt in per action. The principal is the calling ApiClient.
class ApplicationPolicy
  attr_reader :client, :record

  def initialize(client, record)
    @client = client
    @record = record
  end

  def index? = false
  def show? = false
  def create? = false
  def update? = false
  def destroy? = false

  class Scope
    def initialize(client, scope)
      @client = client
      @scope = scope
    end

    # No tenancy yet: subclasses decide what a client may see.
    def resolve = raise(NotImplementedError, "#{self.class} must define #resolve")

    private

    attr_reader :client, :scope
  end
end
