module Counterweight
  # Something in the rows that does not fit a scheme.
  #
  # group:    the name of the group it was found in
  # variable: the target column, or nil when it is about the whole group
  # type:     one of Validation::SEVERITIES' keys
  # severity: :error or :warning
  # details:  a sentence for a person to read
  Issue = Data.define(:group, :variable, :type, :severity, :details) do
    def error?
      severity == :error
    end

    def to_s
      "[#{group}] #{[variable, details].compact.join(': ')}"
    end
  end

  # Checks rows against the groups of a scheme before weighting. Port of
  # weightipy's validate_scheme.
  class Validation
    SEVERITIES = {
      empty_group: :error,
      missing_column: :error,
      missing_answers: :error,
      missing_in_rows: :error,
      missing_in_scheme: :warning
    }.freeze

    # groups: { name => Group }
    def initialize(rows, groups)
      @rows = rows
      @groups = groups
      @selection = Selection.new(rows)
    end

    def issues
      @groups.each_value.flat_map { |group| group_issues(group) }
    end

    private

    def group_issues(group)
      members = @rows.values_at(*@selection.indices(group.filter))
      empty = members.empty? ? [issue(group, nil, :empty_group, 'No row is in this group.')] : []

      empty + group.targets.flat_map do |column, shares|
        variable_issues(column, shares, members).map { |type, details| issue(group, column, type, details) }
      end
    end

    # { type => details } for one target variable of a group.
    def variable_issues(column, shares, members)
      return { missing_column: 'The rows have no such column.' } unless @selection.column?(column)

      members.empty? ? {} : answer_issues(column, shares, members)
    end

    def answer_issues(column, shares, members)
      counts = members.map { Raking.normalize(it[column]) }.tally
      answers = counts.keys.compact
      {
        missing_answers: missing_answers(counts.fetch(nil, 0)),
        missing_in_rows: codes('Categories with a target but no row', positive(shares) - answers),
        missing_in_scheme: codes('Categories in the rows but without a target', answers - shares.keys)
      }.compact
    end

    # A category with a target of 0 may have no row.
    def positive(shares)
      shares.select { |_code, share| share.positive? }.keys
    end

    def missing_answers(count)
      return if count.zero?

      count == 1 ? '1 row has no answer.' : "#{count} rows have no answer."
    end

    def codes(label, codes)
      "#{label}: #{codes.map(&:inspect).join(', ')}." if codes.any?
    end

    def issue(group, variable, type, details)
      Issue.new(group: group.name, variable:, type:, severity: SEVERITIES.fetch(type), details:)
    end
  end
end
