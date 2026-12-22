# Changelog

## 0.3.0 (2026-12-22)

- **Breaking:** weighting raises `EmptyCategoryError` when a category with a
  target above 0 has no row to rake. Schemes with such a category used to be
  weighted, as in weightipy: they now raise until the category gets a target
  of 0 or is merged with another. Before, the category was skipped while the
  others kept their targets, so the weights added up to less than the number
  of rows (or than `total:`), to a total that depended on which variable was
  raked last.
- `EmptyCategoryError#categories` lists every such category, for all variables
  and all groups, as `EmptyCategory` (`group`, `variable`, `code`).
- `validate` now looks for `:missing_in_rows` among the rows that would be
  raked, those with an answer for every target variable, so that it agrees
  with the error. A category whose only rows miss another answer is now
  reported; it was not before. Its details read "no row to rake".
- `validate` no longer misses a category whose code is `false`, with a target
  but no row or in the rows but without a target.
- `Summary#fit` reports how far the weighted sample is from the targets: one
  entry per category with a target (`variable`, `code`, `target`,
  `unweighted`, `weighted`, `gap`), among the rows that were raked.
  `Summary#max_gap` is the largest gap in percentage points, and
  `Summary#on_target?(within:)` compares it with a threshold the caller gives.
  `converged?` keeps its meaning, and the weights do not change.
- `Summary#raked_total` is the number of rows that were raked, next to
  `unweighted_total`.
- `Summary#to_h` gains `raked_total` and `fit`, the latter as an array of
  hashes.
- `Result#weights_by(column)` returns the weights as a hash keyed by a column
  of the rows, such as an interview identifier. It raises `InvalidColumnError`
  when a row has no value for the column or when several rows hold the same
  one. The result keeps the rows it was computed from for this alone: they
  have no reader and stay out of `inspect`, `to_h`, `==`, Marshal and YAML.

## 0.2.0 (2026-12-22)

- Groups: `Rim#add_group` gives a set of rows its own targets, selected by a
  filter (a hash of column => code(s), or a block). Rows in no group get a
  weight of `nil`.
- `Rim#group_targets=` scales the groups to shares of the weighted total.
- `Counterweight.weighting_efficiency` leaves out rows without a weight.
- `Rim#groups` replaces the `group_name` and `targets` readers.
- Line and branch coverage are measured with SimpleCov and held at 100% in CI.
- `total:` scales the weights to a weighted total.
- `Rim.from_h` builds a scheme from a hash of targets, plain or segmented,
  given as counts or shares.
- `Rim.from_rows` and `Rim.from_long_rows` derive the targets from reference
  rows or from a table of totals; `Counterweight::Targets` returns them as a
  hash.
- `Rim#validate` lists what in the rows does not fit a scheme, and
  `Rim#validate!` raises `ValidationError` on an error.
- Sums are Ruby's own. Weights no longer match weightipy's to the last bit but
  to within 1e-12, and the number of raking passes can differ from
  its count. `Counterweight::PairwiseSum` is gone.
- Raking also stops once the weights have settled (a change under 1e-14 per
  row on a pass), so that rounding no longer decides whether a scheme with a
  weight shrinking towards 0 converges.
- Weights are always Floats, whatever the type of the numbers given
  (`BigDecimal`, `Rational`).

## 0.1.0 (2026-12-21)

- Core RIM weighting for a single group of targets, ported from weightipy 0.4.2
  and checked against it.
- Optional weight cap, exact by default; `cap_slack:` reproduces weightipy's cap.
- `Counterweight::Summary` reports totals, efficiency, iterations, weight range
  and convergence.
