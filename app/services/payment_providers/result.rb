module PaymentProviders
  # What a provider answers: :approved (with a reference), :declined, or :error (provider problem). `code` is a
  # short machine-readable reason, never provider internals.
  Result = Data.define(:status, :reference, :code)
end
