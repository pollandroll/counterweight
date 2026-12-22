module Counterweight
  # The raking loop itself, on rows that all have a value for every target
  # variable. Port of weightipy's Rake class.
  class Raking
    # Stands in for a target of zero, which would otherwise wipe a category out.
    ZERO_TARGET = 0.00000001
    # Above this total change in weights on the last pass, raking has stalled
    # rather than converged.
    CONVERGED_BELOW = 0.001
    # Under this change per row on a pass, the weights have settled: what is
    # left is the rounding of the sums, which could keep raking going or stop
    # it at random.
    SETTLED_BELOW = 1e-14

    attr_reader :weights, :iterations

    # targets: [[column, { code => share in percent }], ...]
    # cap: 0 for none.
    def initialize(rows, targets, max_iterations:, convcrit:, cap:, cap_slack:)
      @rows = rows
      @targets = targets
      @size = rows.size
      @cells = cells
      @max_iterations = max_iterations
      @convcrit = convcrit.to_f
      @cap = cap.to_f
      @cap_slack = cap_slack.to_f
    end

    def run
      @weights = Array.new(@size, 1.0)
      @iterations = iterate
      self
    end

    # False when raking stopped at max_iterations, or stalled while the
    # weights were still moving.
    def converged?
      iterations < @max_iterations && @change <= CONVERGED_BELOW
    end

    # How each category with a target ends up against it, once raked.
    def fit
      CategoryFit.all(@rows, @targets, @weights)
    end

    # Integer-valued floats and integers are the same code: 680.0 matches 680.
    def self.normalize(code)
      return code unless code.is_a?(Float)
      return nil if code.nan?

      code.finite? && code == code.floor ? code.to_i : code
    end

    # The places of the rows in each category of a column: { code => indices }.
    def self.indices_by_code(rows, column)
      rows.each_index.group_by { normalize(rows[it][column]) }
    end

    private

    # One [row indices, target count] pair per category that has respondents.
    def cells
      @targets.flat_map do |column, shares|
        indices_by_code = self.class.indices_by_code(@rows, column)
        filled = shares.select { |code, _share| indices_by_code.key?(code) }
        whole = whole(column, shares, filled)

        filled.map { |code, share| [indices_by_code[code], target_count(share, whole)] }
      end
    end

    # What the shares of a variable are out of: 100, or what the categories
    # with respondents add up to when one has none. Its target is so shared
    # among the others, in proportion to theirs, and the targets of the
    # variable still add up to the number of rows.
    def whole(column, shares, filled)
      return 100 if filled.size == shares.size

      sum = filled.sum { |_code, share| share.to_f }
      # Nothing to share the targets among: raking would bring every weight
      # to nearly 0.
      raise InvalidTargetsError, nothing_to_rake(column) if sum.zero?

      sum
    end

    def nothing_to_rake(column)
      %(No category of the variable "#{column}" has both a respondent and a target above 0.)
    end

    def target_count(share, whole)
      count = share.to_f / whole * @size
      count.zero? ? ZERO_TARGET : count
    end

    # Stops once a pass no longer cuts the total change in weights by at least
    # convcrit. Returns the number of the pass it stopped at.
    def iterate
      @change = 999_999.0
      previous_change = 99_999_999_999.0
      (1..@max_iterations).each do |iteration|
        return iteration if settled? || @change >= (1 - @convcrit) * previous_change

        previous_change = @change
        @change = rake_once
      end
      @max_iterations
    end

    def settled?
      @change <= SETTLED_BELOW * @size
    end

    # Rakes on every variable in turn, then returns the total change in weights.
    def rake_once
      previous = @weights.dup
      @cells.each { |indices, target| rake(indices, target) }
      (@cap_slack.zero? ? cap_exactly : cap_with_slack) if @cap.positive?
      (0...@size).sum { (@weights[it] - previous[it]).abs }
    end

    def rake(indices, target)
      multiplier = target / @weights.values_at(*indices).sum
      indices.each { @weights[it] *= multiplier }
    end

    # Brings every weight to the cap or under, and hands the weight taken off
    # to the rows still under it, so that the weighted total does not change.
    # A row brought to the cap stays there; each round caps at least one more
    # row, so this ends.
    def cap_exactly
      return unless @weights.max > @cap

      free = @weights.each_index.to_a
      loop do
        over, free = free.partition { @weights[it] > @cap }
        break if over.empty? || free.empty?

        redistribute(over, free)
      end
      @weights.map! { [it, @cap].min }
    end

    def redistribute(over, free)
      excess = over.sum { @weights[it] - @cap }
      factor = 1 + (excess / free.sum { @weights[it] })
      over.each { @weights[it] = @cap }
      free.each { @weights[it] *= factor }
    end

    # weightipy's cap: clamp, bring the mean back to 1, and repeat until the
    # largest weight is within cap_slack of the cap. It never lands on the cap
    # itself, hence the slack.
    def cap_with_slack
      limit = @cap + @cap_slack
      while @weights.max > limit
        @weights.map! { [it, limit].min }
        mean = @weights.sum / @size
        @weights.map! { it / mean }
      end
    end
  end
end
