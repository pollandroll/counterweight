module Counterweight
  # The outcome of raking one group of targets.
  #
  # unweighted_total: number of rows
  # raked_total:      number of rows that were raked: those with an answer for
  #                   every target variable
  # weighted_total:   sum of the weights
  # efficiency:       Kish's weighting efficiency, in percent
  # iterations:       raking passes run
  # converged:        whether raking settled before max_iterations
  # fit:              one CategoryFit per category with a target
  Summary = Data.define(
    :unweighted_total, :raked_total, :weighted_total, :efficiency, :iterations, :min_weight, :max_weight,
    :converged, :fit
  ) do
    alias_method :converged?, :converged

    def weight_ratio
      max_weight / min_weight
    end

    # The largest distance between a category and its target, in percentage
    # points: 0 for a group without targets, which has none to miss.
    def max_gap
      fit.map { it.gap.abs }.max || 0.0
    end

    # Whether every category is within that many percentage points of its
    # target. Raking can converge and still miss the targets, so this is to be
    # read along with #converged?.
    def on_target?(within:)
      max_gap <= within
    end

    # Plain values all the way down, so that the hash can be stored as JSON.
    def to_h
      super.merge(fit: fit.map(&:to_h))
    end
  end
end
