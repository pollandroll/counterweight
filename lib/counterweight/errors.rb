module Counterweight
  class Error < StandardError; end

  # The targets of a variable do not add up to 100, or its column is absent.
  class InvalidTargetsError < Error; end

  # weightipy needs a cap strictly above 1.
  class InvalidCapError < Error; end

  # Every row, or every row of a group, misses an answer for at least one
  # target variable.
  class NoCompleteRowsError < Error; end

  # A category with a target above 0 and no row to rake: nobody is in it, or
  # everyone in it misses an answer for another target variable.
  #
  # group:    the name of its group
  # variable: its target column
  # code:     the category, as the targets name it
  EmptyCategory = Data.define(:group, :variable, :code)

  # Categories with a target above 0 have no row to rake. #categories holds
  # every one of them, as EmptyCategory, for all variables and all groups.
  class EmptyCategoryError < Error
    attr_reader :categories

    def initialize(categories)
      @categories = categories
      listed = categories.group_by { [it.group, it.variable] }.map do |(group, variable), found|
        "[#{group}] #{variable}: #{found.map { it.code.inspect }.join(', ')}"
      end
      super("Categories with a target have no row to rake:\n#{listed.join("\n")}\n" \
            'Rows without an answer for every target variable are not raked. ' \
            'Give each category a target of 0, or merge it with another.')
    end
  end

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
