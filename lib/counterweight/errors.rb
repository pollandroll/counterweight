module Counterweight
  class Error < StandardError; end

  # The targets of a variable do not add up to 100, or its column is absent.
  class InvalidTargetsError < Error; end

  # weightipy needs a cap strictly above 1.
  class InvalidCapError < Error; end

  # Every row misses an answer for at least one target variable.
  class NoCompleteRowsError < Error; end
end
