require_relative 'counterweight/version'
require_relative 'counterweight/errors'
require_relative 'counterweight/category_fit'
require_relative 'counterweight/summary'
require_relative 'counterweight/result'
require_relative 'counterweight/raking'
require_relative 'counterweight/group'
require_relative 'counterweight/selection'
require_relative 'counterweight/weighting'
require_relative 'counterweight/validation'
require_relative 'counterweight/targets'
require_relative 'counterweight/rim'

# RIM weighting (iterative raking) for survey data. A port of weightipy.
module Counterweight
  # The cap tolerance weightipy applies, after the R package anesrake. Pass it
  # as cap_slack to cap as weightipy does.
  WEIGHTIPY_CAP_SLACK = 0.0001

  # Weight rows (an array of hashes) with a Rim scheme.
  def self.weight(rows, scheme)
    scheme.weight(rows)
  end

  # Kish's weighting efficiency, as a percentage. Rows without a weight (nil)
  # are left out.
  def self.weighting_efficiency(weights)
    weights = weights.compact
    100 * (weights.sum**2) / (weights.size * weights.sum { it**2 })
  end
end
