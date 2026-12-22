require_relative 'counterweight/version'
require_relative 'counterweight/errors'
require_relative 'counterweight/summary'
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

  # weights: one per input row, in the same order; nil for a row in no group.
  # report: { group name => Summary }.
  # rows: the rows that were weighted, for #weights_by.
  Result = Data.define(:weights, :report, :rows) do
    def initialize(weights:, report:, rows: nil) = super

    # The summary of a scheme that has a single group.
    def summary
      raise Error, 'This scheme has several groups: read #report instead.' unless report.size == 1

      report.each_value.first
    end

    # The weights as a hash, keyed by the value each row holds in a column
    # that identifies it: { row[column] => weight }. A row in no group is kept,
    # with a weight of nil.
    def weights_by(column)
      raise Error, 'This result does not hold the rows it was computed from.' if rows.nil?

      rows.each_with_index.with_object({}) do |(row, index), by_value|
        value = row[column]
        raise InvalidColumnError, %(The row at index #{index} has no value for "#{column}".) if value.nil?
        raise InvalidColumnError, %(Several rows hold #{value.inspect} for "#{column}".) if by_value.key?(value)

        by_value[value] = weights[index]
      end
    end

    # The rows are left out of every printed form, so that respondents'
    # answers do not end up in logs or error reports.
    def inspect
      "#<data #{self.class.name} weights=#{weights.inspect}, report=#{report.inspect}>"
    end
    alias_method :to_s, :inspect

    def pretty_print(printer)
      printer.group(1, "#<data #{self.class.name}", '>') do
        printer.breakable
        printer.text('weights=')
        printer.pp(weights)
        printer.comma_breakable
        printer.text('report=')
        printer.pp(report)
      end
    end
  end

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
