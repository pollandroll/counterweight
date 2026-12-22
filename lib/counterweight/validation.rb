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
      without_rows = empty_categories(group, members)

      empty + group.targets.flat_map do |column, shares|
        found = variable_issues(column, shares, members, without_rows.fetch(column, []))
        found.map { |type, details| issue(group, column, type, details) }
      end
    end

    # { type => details } for one target variable of a group.
    # without_rows: its categories with a target but no row to rake.
    def variable_issues(column, shares, members, without_rows)
      return { missing_column: 'The rows have no such column.' } unless @selection.column?(column)

      members.empty? ? {} : answer_issues(column, shares, members, without_rows)
    end

    def answer_issues(column, shares, members, without_rows)
      counts = members.map { Raking.normalize(it[column]) }.tally
      answers = counts.keys.compact
      {
        missing_answers: missing_answers(counts.fetch(nil, 0)),
        missing_in_rows: codes('Categories with a target but no row to rake', without_rows),
        missing_in_scheme: codes('Categories in the rows but without a target', answers - shares.keys)
      }.compact
    end

    # { column => codes } of the categories weighting would refuse: those with
    # a target above 0 that none of the rows to rake is in. When no row can be
    # raked at all, for want of answers or of a column, weighting fails for
    # that instead, and the categories are looked for in every row.
    def empty_categories(group, members)
      raked = members.select { group.complete?(it) }
      group.empty_categories(raked.empty? ? members : raked).group_by(&:variable).transform_values { it.map(&:code) }
    end

    def missing_answers(count)
      return if count.zero?

      count == 1 ? '1 row has no answer.' : "#{count} rows have no answer."
    end

    def codes(label, codes)
      "#{label}: #{codes.map(&:inspect).join(', ')}." unless codes.empty?
    end

    def issue(group, variable, type, details)
      Issue.new(group: group.name, variable:, type:, severity: SEVERITIES.fetch(type), details:)
    end
  end
end
