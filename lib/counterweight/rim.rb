module Counterweight
  # A weighting scheme: target shares per variable, and the raking settings.
  # Port of weightipy's Rim class (single group of targets for now).
  class Rim
    DEFAULT_GROUP = '_default_name_'.freeze
    # Same tolerance as numpy.allclose(sum, 100).
    TARGET_SUM_TOLERANCE = 1e-8 + (1e-5 * 100)

    attr_reader :name, :max_iterations, :convcrit, :cap, :cap_slack, :group_name, :targets

    # name: optional label for the scheme.
    # cap: maximum weight, strictly above 1; 0 for none.
    # cap_slack: 0 holds every weight to the cap exactly; WEIGHTIPY_CAP_SLACK
    # caps as weightipy does, letting weights exceed the cap by that much.
    def initialize(name = nil, max_iterations: 1000, convcrit: 0.01, cap: 0, cap_slack: 0)
      raise InvalidCapError, 'Cap may not be less than or equal to 1.' if cap.positive? && cap <= 1

      @name = name
      @max_iterations = max_iterations
      @convcrit = convcrit
      @cap = cap
      @cap_slack = cap_slack
      @group_name = DEFAULT_GROUP
      @targets = []
    end

    # targets: { column => { code => share in percent } }, or an array of such
    # hashes. Variables are raked in the order given.
    def set_targets(targets, group_name: DEFAULT_GROUP)
      @group_name = group_name
      @targets = (targets.is_a?(Hash) ? [targets] : targets).flat_map(&:to_a).map do |column, shares|
        [column, shares.to_h { |code, share| [Raking.normalize(code), share.to_f] }]
      end
      check_target_sums
      self
    end

    # rows: an array of hashes holding one key per target column. A row with a
    # missing answer (nil or NaN) for any target variable is left out of the
    # raking and gets a weight of 1.
    def weight(rows)
      check_columns(rows)
      complete = complete_indices(rows)
      raking = Raking.new(rows.values_at(*complete), targets, max_iterations:, convcrit:, cap:, cap_slack:).run
      weights = spread(raking.weights, complete, rows.size)

      Result.new(weights:, report: { group_name => summary(raking, weights) })
    end

    private

    def check_target_sums
      targets.each do |column, shares|
        sum = shares.values.sum
        next if (sum - 100).abs <= TARGET_SUM_TOLERANCE

        raise InvalidTargetsError,
              %(The targets for the variable "#{column}" do not add up to 100. Target sum is: #{sum})
      end
    end

    def check_columns(rows)
      targets.map(&:first).each do |column|
        raise InvalidTargetsError, %(Column "#{column}" not found in the rows.) if rows.none? { it.key?(column) }
      end
    end

    def complete_indices(rows)
      indices = rows.each_index.select { complete?(rows[it]) }
      raise NoCompleteRowsError, 'No row has an answer for every target variable.' if indices.empty?

      indices
    end

    def complete?(row)
      targets.none? { |column, _| Raking.normalize(row[column]).nil? }
    end

    # Puts each raked weight back at its row; the other rows keep a weight of 1.
    def spread(raked, indices, size)
      weights = Array.new(size, 1.0)
      indices.zip(raked) { |index, weight| weights[index] = weight }
      weights
    end

    # As in weightipy, the totals cover every row while the other figures only
    # cover the rows that were raked.
    def summary(raking, weights)
      min_weight, max_weight = raking.weights.minmax
      Summary.new(
        unweighted_total: weights.size,
        weighted_total: weights.sum,
        efficiency: Counterweight.weighting_efficiency(raking.weights),
        iterations: raking.iterations,
        min_weight:,
        max_weight:,
        converged: raking.converged?
      )
    end
  end
end
