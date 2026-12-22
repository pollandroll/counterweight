module Counterweight
  # One group of a scheme: the rows it applies to, and the targets they are
  # raked to.
  class Group
    # Same tolerance as numpy.allclose(sum, 100).
    TARGET_SUM_TOLERANCE = 1e-8 + (1e-5 * 100)

    attr_reader :name, :filter, :targets, :columns

    # filter: nil for every row, { column => code or array of codes } for the
    # rows that match on every column (a nil code matches a missing answer),
    # or anything answering #call(row).
    # targets: { column => { code => share in percent } }, or an array of such
    # hashes. Variables are raked in the order given.
    def initialize(name, targets:, filter: nil)
      @name = name
      @filter = filter.is_a?(Hash) ? filter.transform_values { codes(it) } : filter
      @targets = (targets.is_a?(Hash) ? [targets] : targets).flat_map(&:to_a).map do |column, shares|
        [column, shares.to_h { |code, share| [Raking.normalize(code), share.to_f] }]
      end
      @columns = @targets.map(&:first)
      check_filter
      check_target_sums
    end

    # Whether the row has an answer (neither nil nor NaN) for every target
    # variable.
    def complete?(row)
      columns.none? { Raking.normalize(row[it]).nil? }
    end

    # The rows that are raked: those with an answer for every target variable.
    def complete(rows)
      rows.select { complete?(it) }
    end

    # The categories with a target above 0 that none of the rows is in, as
    # EmptyCategory, in the order of the targets. A category nobody is in may
    # have a target of 0.
    def empty_categories(rows)
      targets.flat_map do |column, shares|
        answers = rows.to_set { Raking.normalize(it[column]) }
        empty = shares.select { |code, share| share.positive? && !answers.include?(code) }
        empty.keys.map { EmptyCategory.new(group: name, variable: column, code: it) }
      end
    end

    private

    def codes(given)
      (given.is_a?(Array) ? given : [given]).map { Raking.normalize(it) }.uniq
    end

    def check_filter
      return if filter.nil? || filter.is_a?(Hash) || filter.respond_to?(:call)

      raise ArgumentError, 'A filter is a hash of column => code(s), or answers #call(row).'
    end

    def check_target_sums
      targets.each do |column, shares|
        sum = shares.values.sum
        next if (sum - 100).abs <= TARGET_SUM_TOLERANCE

        raise InvalidTargetsError,
              %(The targets for the variable "#{column}" do not add up to 100. Target sum is: #{sum})
      end
    end
  end
end
