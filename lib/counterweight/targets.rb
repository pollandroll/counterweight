module Counterweight
  # Targets as a plain hash, in the two shapes weightipy calls scheme dicts:
  #
  #   { column => { code => count or share } }
  #
  # or, to weight each segment of the rows to its own targets:
  #
  #   { segment_by: column,
  #     segment_targets: { segment => count or share },
  #     segments: { segment => { column => { code => count or share } } } }
  #
  # This module derives such a hash from reference data, and Rim.from_h turns
  # one into a scheme. Port of weightipy's scheme module. Each sum is taken as
  # pandas or Python takes it, to round as they do.
  module Targets
    # The name weightipy gives the only group of a scheme without segments.
    GLOBAL_GROUP = 'global_group'.freeze

    module_function

    # Targets from reference rows that each stand for a number of people, such
    # as census microdata.
    # columns: the variables to derive targets for.
    # frequency: the column that holds the number, or weight, of each row.
    # segment_by: a column to derive separate targets for each value of.
    def from_rows(rows, columns:, frequency:, segment_by: nil)
      distributions = ->(subset) { columns.to_h { [it, sums_by_code(subset, it, frequency)] } }
      return distributions.call(rows) unless segment_by

      segmented(rows, segment_by) { |subset| [total(subset.map { it[frequency] }), distributions.call(subset)] }
    end

    # Targets from a table of totals, one row per category of a variable.
    # variable, category, value: the columns that hold the name of the
    # variable, the code of the category and its count or share.
    # segment_by: a column that tells which segment a row gives a total for.
    # The size of a segment is the sum of its first variable.
    def from_long_rows(rows, variable:, category:, value:, segment_by: nil)
      distributions = ->(subset) { subset.transform_values { |group| group.to_h { it.values_at(category, value) } } }
      return distributions.call(rows.group_by { it[variable] }) unless segment_by

      segmented(rows, segment_by) do |subset|
        by_variable = subset.group_by { it[variable] }
        [total(by_variable.each_value.first.map { it[value] }), distributions.call(by_variable)]
      end
    end

    # Sets the groups of a scheme from a targets hash. Counts and shares are
    # both brought to percentages.
    # derived: whether the hash comes straight from from_rows or
    # from_long_rows. weightipy then adds up the sizes of the segments as
    # numpy does, left to right, where Python's sum compensates.
    def apply(scheme, targets, derived: false)
      segment_by, sizes, segments = %i[segment_by segment_targets segments].map { targets[it] || targets[it.to_s] }
      return scheme.set_targets(percentages(targets), group_name: GLOBAL_GROUP) unless segment_by && segments

      segments.each do |segment, distributions|
        scheme.add_group(segment, filter: { segment_by => segment_codes(segment) }, targets: percentages(distributions))
      end
      scheme.tap { it.group_targets = segment_shares(sizes || {}, derived) }
    end

    # One entry per value of the column, in order, as { segment_targets:, segments: }.
    def segmented(rows, column)
      segments = by_code(rows, column).to_h { |segment, subset| [segment.to_s, yield(subset)] }
      { segment_by: column, segment_targets: segments.transform_values(&:first),
        segments: segments.transform_values(&:last) }
    end

    # { code => sum of the frequencies of its rows }, codes in order. Rows
    # without a code or a frequency are left out, as pandas leaves them.
    def sums_by_code(rows, column, frequency)
      by_code(rows, column).transform_values { |group| kahan_sum(group.map { it[frequency] }.reject { missing?(it) }) }
    end

    # { code => its rows }, codes in order, without the rows that have none.
    def by_code(rows, column)
      groups = rows.group_by { Raking.normalize(it[column]) }.except(nil)
      groups.sort_by(&:first).to_h
    rescue ArgumentError
      # Codes of several types have no order: they stay as first met.
      groups
    end

    # The sum of a pandas group: compensated, unlike numpy's.
    def kahan_sum(values)
      return values.sum if values.all?(Integer)

      sum = compensation = 0.0
      values.each do |value|
        corrected = value - compensation
        raised = sum + corrected
        compensation = (raised - sum) - corrected
        sum = raised
      end
      sum
    end

    # The sum of a pandas column: numpy's, with a missing value counted as 0.
    def total(values)
      values = values.map { missing?(it) ? 0 : it }
      values.all?(Integer) ? values.sum : PairwiseSum.sum(values.map(&:to_f))
    end

    def missing?(value)
      Raking.normalize(value).nil?
    end

    def percentages(distributions)
      distributions.to_h do |column, shares|
        sum = python_sum(shares.values)
        raise InvalidTargetsError, %(The targets for the variable "#{column}" add up to zero.) if sum.zero?

        [column, shares.transform_values { it.fdiv(sum) * 100 }]
      end
    end

    def segment_shares(sizes, derived)
      sum = derived ? sizes.values.inject(0, :+) : python_sum(sizes.values) # rubocop:disable Performance/Sum
      raise InvalidGroupTargetsError, 'The segment targets add up to zero.' if sum.zero?

      sizes.transform_values { it.fdiv(sum) * 100 }
    end

    # Python's sum. Whole numbers add up exactly and the first float joins
    # them plainly. From then on a float is added with compensation, as
    # Array#sum adds it, and a whole number without.
    def python_sum(values)
      integers = values.take_while { it.is_a?(Integer) }
      first, *others = values.drop(integers.size)
      return integers.sum unless first

      compensation = 0.0
      sum = others.inject(integers.sum + first) do |sum, value|
        raised = sum + value
        compensation += lost(sum, value, raised) unless value.is_a?(Integer)
        raised
      end
      sum + compensation
    end

    # What adding value to sum rounded off.
    def lost(sum, value, raised)
      sum.abs >= value.abs ? (sum - raised) + value : (value - raised) + sum
    end

    # A segment named "1" holds the rows coded "1" and those coded 1, and a
    # segment named "north" those coded "north" and those coded :north.
    def segment_codes(segment)
      name = segment.to_s
      [segment, name, name.to_sym, Float(name, exception: false)].compact
    end

    private_class_method :segmented, :sums_by_code, :by_code, :kahan_sum, :total, :missing?, :percentages,
                         :segment_shares, :python_sum, :lost, :segment_codes
  end
end
