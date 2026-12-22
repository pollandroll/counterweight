module Counterweight
  # How one category of a target variable ends up against its target, among
  # the rows that were raked.
  #
  # variable, code: the category, as the targets name it
  # target:         the share asked for, in percent
  # unweighted:     its share of the rows, in percent
  # weighted:       its share of the weights, in percent
  # gap:            weighted - target, in percentage points; negative when the
  #                 category is under-represented
  CategoryFit = Data.define(:variable, :code, :target, :unweighted, :weighted, :gap) do
    # One entry per category with a target, in the order of the targets. A
    # category that no row is in has shares of 0. The shares are out of every
    # row given, those in a category without a target included.
    #
    # targets: [[column, { code => share in percent }], ...]
    # weights: one per row.
    def self.all(rows, targets, weights)
      targets.flat_map do |variable, shares|
        indices_by_code = rows.each_index.group_by { Raking.normalize(rows[it][variable]) }
        shares.map { |code, target| of(variable, code, target, indices_by_code.fetch(code, []), weights) }
      end
    end

    # indices: the rows in the category, as places in the weights.
    def self.of(variable, code, target, indices, weights)
      unweighted = 100.0 * indices.size / weights.size
      weighted = 100 * weights.values_at(*indices).sum / weights.sum
      new(variable:, code:, target:, unweighted:, weighted:, gap: weighted - target)
    end
  end
end
