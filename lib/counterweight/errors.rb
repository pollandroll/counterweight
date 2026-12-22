module Counterweight
  class Error < StandardError; end

  # The targets of a variable do not add up to 100, its column is absent, or
  # none of its categories has both a respondent and a target above 0.
  class InvalidTargetsError < Error; end

  # weightipy needs a cap strictly above 1.
  class InvalidCapError < Error; end

  # Every row, or every row of a group, misses an answer for at least one
  # target variable.
  class NoCompleteRowsError < Error; end

  # The group targets do not match the groups, or a row is in several groups.
  class InvalidGroupTargetsError < Error; end

  # The column given to Result#weights_by does not identify each row: a row
  # has no value for it, or several rows hold the same one.
  class InvalidColumnError < Error; end

  # Rim#validate! found rows that do not fit the scheme. #issues holds
  # everything found, warnings included.
  class ValidationError < Error
    attr_reader :issues

    def initialize(issues)
      @issues = issues
      super("Validation failed:\n#{issues.select(&:error?).join("\n")}")
    end
  end
end
