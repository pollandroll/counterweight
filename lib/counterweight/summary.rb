module Counterweight
  # The outcome of raking one group of targets.
  #
  # unweighted_total: number of rows
  # weighted_total:   sum of the weights
  # efficiency:       Kish's weighting efficiency, in percent
  # iterations:       raking passes run
  # converged:        whether raking settled before max_iterations
  Summary = Data.define(
    :unweighted_total, :weighted_total, :efficiency, :iterations, :min_weight, :max_weight, :converged
  ) do
    alias_method :converged?, :converged

    def weight_ratio
      max_weight / min_weight
    end
  end
end
