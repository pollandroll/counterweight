module Counterweight
  class Error < StandardError; end

  # The targets of a variable do not add up to 100, or its column is absent.
  class InvalidTargetsError < Error; end

  # weightipy needs a cap strictly above 1.
  class InvalidCapError < Error; end

  # Every row, or every row of a group, misses an answer for at least one
  # target variable.
  class NoCompleteRowsError < Error; end

  # The group targets do not match the groups, or a row is in several groups.
  class InvalidGroupTargetsError < Error; end
end
