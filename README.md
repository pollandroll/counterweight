# Counterweight

RIM weighting (iterative raking) for survey data, in plain Ruby.

Counterweight computes one weight per respondent so that a sample matches known
population shares on several variables at once, such as gender, age and region.

It is a Ruby port of [weightipy](https://github.com/kaitumisuuringute-keskus/Weightipy)
0.4.2 and is checked against it: on every reference case, in its
weightipy-compatible mode, the weights are within 1e-12 of weightipy's
(relative to the weight, for weights above 1).

> **Status: early.** Everything weightipy offers to weight a survey is ported:
> raking, the weight cap, filtered groups, group targets, the weighted total,
> the scheme builders and validation.

## Installation

```ruby
gem 'counterweight'
```

Requires Ruby 3.4 or later. No runtime dependencies.

## Usage

```ruby
require 'counterweight'

rows = [
  { id: 1, gender: 'male',   age: '18-34' },
  { id: 2, gender: 'male',   age: '35+' },
  { id: 3, gender: 'male',   age: '18-34' },
  { id: 4, gender: 'female', age: '35+' }
]

scheme = Counterweight::Rim.new(cap: 4)
scheme.set_targets({
  gender: { 'male' => 49, 'female' => 51 },
  age: { '18-34' => 30, '35+' => 70 }
})

result = Counterweight.weight(rows, scheme)

result.weights             # one weight per row, in the same order
result.summary.efficiency  # 73.27
result.summary.converged?  # true
```

Targets are shares in percent and must add up to 100 for each variable.
Variables are raked in the order given.

### Weights by row identifier

Rows can carry columns the scheme does not use, such as an identifier.
`weights_by` returns the weights as a hash keyed by such a column:

```ruby
result.weights_by(:id)  # { 1 => 0.6, 2 => 0.76, 3 => 0.6, 4 => 2.04 }
```

The result keeps the rows it was computed from, so sorting or filtering your
array afterwards does not shift the weights. `weights_by` raises
`InvalidColumnError` when a row has no value for the column, or when several
rows hold the same one. A row in no group is kept, with a weight of `nil`. As
for a code, `501.0` and `501` are the same value, and the key is the integer.

The rows are for `weights_by` alone. So that respondents' answers do not end
up in logs or in a cache, the result has no reader for them and leaves them
out of `inspect`, `to_h`, `==`, Marshal and YAML. A result that was dumped and
loaded again, or copied with `with`, has lost them: call `weights_by` before
caching, and cache the hash.

### Groups and filters

A scheme can hold several groups, each with its own filter and targets. Each
group is raked on its own rows.

```ruby
scheme = Counterweight::Rim.new(cap: 4)
scheme.add_group('men', filter: { gender: 'male' }, targets: { age: { '18-34' => 30, '35+' => 70 } })
scheme.add_group('women', filter: { gender: 'female' }, targets: { age: { '18-34' => 25, '35+' => 75 } })

result = scheme.weight(rows)
result.report['men'].efficiency
```

A filter is one of:

- a hash, `{ column => code }` or `{ column => [codes] }`: the rows that match
  on every column;
- a block, or anything that answers `call(row)`:
  `scheme.add_group('adults', targets: ...) { it[:age] >= 18 }`.

A row in no group gets no weight: `result.weights` holds `nil` for it. A row in
several groups takes its weight from the last one.

`group_targets=` sets the share of the weighted total each group should hold.
Each group is rescaled as a whole, so the balance reached inside it is kept.

```ruby
scheme.group_targets = { 'men' => 49, 'women' => 51 }
```

Shares are percentages adding up to 100, or fractions adding up to 1. Every
group needs a share, and no row may be in two groups.

`set_targets(targets)` sets the targets of a scheme's only group, and
`group_name:` names it. In a scheme with several groups, it replaces the
targets of the group named and keeps its filter.

### Schemes from a hash

`Rim.from_h` builds a scheme from a plain hash, such as one read from JSON. The
targets may be counts or shares of any total: they are brought to percentages.

```ruby
scheme = Counterweight::Rim.from_h({
  gender: { 'male' => 4821, 'female' => 5179 },
  age: { '18-34' => 0.3, '35+' => 0.7 }
}, cap: 4)
```

A segmented hash weights each segment of the rows to its own targets, and the
segments to their sizes. It makes one group per segment, filtered on the
`segment_by` column, and sets the group targets.

```ruby
scheme = Counterweight::Rim.from_h({
  segment_by: :region,
  segment_targets: { 'north' => 1200, 'south' => 2800 },
  segments: {
    'north' => { gender: { 'male' => 49, 'female' => 51 } },
    'south' => { gender: { 'male' => 47, 'female' => 53 } }
  }
})
```

The three keys can be symbols or strings. A segment named after a number, such
as `'1'`, holds the rows coded `'1'` and those coded `1`, and a segment named
`'north'` holds the rows coded `'north'` and those coded `:north`. The group of a hash
without segments is named `global_group`.

### Schemes from reference data

`Rim.from_rows` derives the targets from reference rows that each stand for a
number of people, such as census microdata. `frequency:` names the column that
holds that number, and `segment_by:` asks for a segmented scheme.

```ruby
census = [
  { region: 'north', gender: 'male', age: '18-34', n: 1250.5 },
  { region: 'south', gender: 'female', age: '35+', n: 980 }
  # ...
]

scheme = Counterweight::Rim.from_rows(census, columns: %i[gender age], frequency: :n, segment_by: :region)
```

`Rim.from_long_rows` does the same from a table of totals, with one row per
category of a variable. The size of a segment is the sum of its first variable.

```ruby
table = [
  { variable: :gender, category: 'male', value: 4821 },
  { variable: :gender, category: 'female', value: 5179 },
  { variable: :age, category: '18-34', value: 3000 },
  { variable: :age, category: '35+', value: 7000 }
]

scheme = Counterweight::Rim.from_long_rows(table, variable: :variable, category: :category, value: :value)
```

Both take the name and the options of a scheme, like `Rim.from_h`.
`Counterweight::Targets.from_rows` and `.from_long_rows` return the hash itself,
to store it or to change it before `Rim.from_h`.

### Validation

`validate` checks rows against a scheme before weighting, and returns what
does not fit as an array of `Counterweight::Issue`.

```ruby
scheme.validate(rows).each { puts it }
# [men] age: 3 rows have no answer.
# [men] region: Categories in the rows but without a target: "centre".
```

| `type` | `severity` | Meaning |
|---|---|---|
| `:empty_group` | `:error` | The filter of the group keeps no row, so weighting would raise. |
| `:missing_column` | `:error` | No row has the column of a target variable. |
| `:missing_answers` | `:error` | Rows of the group have no answer for the variable. |
| `:missing_in_rows` | `:error` | Categories have a target above 0 but no row to rake in the group, so weighting would raise. |
| `:missing_in_scheme` | `:warning` | Categories of the rows have no target. |

An issue also holds its `group`, its `variable` (`nil` for an empty group) and
`details`, a sentence to read. `validate!` raises
`Counterweight::ValidationError` when there is an error, with every issue in
its `issues`, and returns the warnings otherwise.

Weighting does not validate. Rows with missing answers or with categories
without a target are weighted as described under "Behaviours worth knowing";
an empty group, a missing column and a category with a target but no row to
rake make weighting raise.

### Empty categories

A category with a target above 0 needs at least one row to rake. Otherwise
raking would skip it while the other categories keep their targets, and the
weights would add up to less than the number of rows. Weighting raises
instead, before raking anything:

```ruby
begin
  scheme.weight(rows)
rescue Counterweight::EmptyCategoryError => e
  e.categories.each { p it.to_h }
  # { group: 'men', variable: :age, code: 'old' }
  # { group: 'women', variable: :region, code: 'east' }
end
```

- `categories` lists every such category at once, for all variables and all
  groups, in the order of the groups and of their targets. A code is the one
  given in the targets, a whole float alone becoming an integer.
- The rows to rake are those with an answer for every target variable. A
  category whose only rows miss another answer is empty too.
- A category nobody is in may have a target of 0. To weight all the same, set
  its target to 0 and give its share to another category, or merge the two.
- `validate` reports the same categories as `:missing_in_rows`. When no row of
  a group can be raked at all, weighting raises `NoCompleteRowsError` instead,
  and `validate` then looks for the categories in every row of the group.

### Options

| Option | Default | Meaning |
|---|---|---|
| `cap:` | `0` | Maximum weight, strictly above 1. `0` means no cap. |
| `cap_slack:` | `0` | `0` holds every weight to the cap exactly. See below. |
| `max_iterations:` | `1000` | Upper bound on raking passes. |
| `convcrit:` | `0.01` | Raking stops once a pass no longer cuts the total change in weights by at least this share, or once the weights have settled. |
| `total:` | `0` | Weighted total to scale the weights to. `0` leaves them at a mean of 1. |

### Summary

`result.report` holds one `Counterweight::Summary` per group, keyed by group
name. `result.summary` is the short form for a scheme with a single group.

| Reader | Meaning |
|---|---|
| `unweighted_total` | Number of rows in the group |
| `raked_total` | Number of those rows that were raked: the ones with an answer for every target variable |
| `weighted_total` | Sum of their weights, after any scaling to group targets or to a total |
| `efficiency` | Kish's weighting efficiency, in percent |
| `iterations` | Raking passes run |
| `min_weight`, `max_weight` | Smallest and largest raked weight, before any scaling |
| `weight_ratio` | Largest weight divided by the smallest |
| `converged?` | `false` when raking stopped at `max_iterations` or stalled |
| `fit` | One entry per category with a target: see below |
| `max_gap` | Largest distance between a category and its target, in percentage points |
| `on_target?(within:)` | Whether `max_gap` is at most `within` |

`summary.to_h` gives the stored values as a hash, the entries of `fit` as
hashes too, so that it can be stored as JSON.

### Distance to the targets

`converged?` says that the weights stopped moving, not that they meet the
targets. `fit` says where each category ended up:

```ruby
summary.fit.each { p it.to_h }
# { variable: :age, code: 'young', target: 30.0, unweighted: 5.0, weighted: 20.0, gap: -10.0 }
# { variable: :age, code: 'old', target: 70.0, unweighted: 95.0, weighted: 80.0, gap: 10.0 }

summary.max_gap                 # 10.0
summary.on_target?(within: 0.5) # false
```

| Reader | Meaning |
|---|---|
| `variable`, `code` | The category, as the targets name it |
| `target` | Share asked for, in percent |
| `unweighted` | Share of the raked rows in the category, in percent |
| `weighted` | Share of their weights, in percent |
| `gap` | `weighted - target`, in percentage points: negative when the category is under-represented |

- The entries come in the order of the targets. A code is the one given in the
  targets, a whole float alone becoming an integer (`680.0` is `680`).
- `within:` is required. What gap is acceptable depends on the study, so the
  caller decides.
- The shares are among the rows that were raked, within the group, before any
  scaling to group targets or to a total. Rows left out for want of an answer
  do not count: compare `raked_total` with `unweighted_total` to see how much
  of the group the figures cover.
- A category nobody is in can only have a target of 0, as weighting raises
  otherwise: it has an entry, with shares of 0.
- A category in the rows but without a target has no entry. Its rows are raked
  on the other variables and count in the shares, so the categories of its
  variable then fall short of their targets together.

Raking can converge and still miss the targets, for two reasons:

1. **The cap is too low.** Some weights sit at the cap (`max_weight` equals
   it). Raise the cap, or merge small categories.
2. **The targets contradict each other.** For instance `gender` asks for 60%
   of men while a combined `gender_age` variable has male categories adding up
   to 40%. No weight is at the cap, yet the
   variable raked last meets its targets and the other misses its own by 20
   points. Raising the cap or merging categories does not help: the targets
   themselves have to be fixed. The gem cannot tell that one variable is built
   from another, so finding this is up to the caller.

### The cap

With a cap, no weight ends above it. After each raking pass, the weights over
the cap are brought down to it and the weight taken off is shared among the
other rows, in proportion to their weights, so the weighted total is unchanged.

weightipy caps differently: it clamps, rescales every weight to a mean of 1 and
repeats, which approaches the cap without reaching it, so it stops within
0.0001 of it. With `cap: 4` its largest weight can be 4.0001. To reproduce
weightipy's weights, ask for the same slack:

```ruby
Counterweight::Rim.new(cap: 4, cap_slack: Counterweight::WEIGHTIPY_CAP_SLACK)
```

Both methods meet the targets equally well; they differ by the slack only.

### Behaviours worth knowing

These follow weightipy.

- A row with a missing answer (`nil` or `NaN`) on any target variable is left
  out of the raking and gets a weight of 1. The two totals of the summary count
  such rows; the other figures do not.
- A category present in the rows but absent from the targets is never raked.
- A target of 0 is treated as a tiny positive count, not as zero.
- A cap that the targets cannot be met under wins: the weights respect the cap
  and miss the targets.
- A `total` scales the raked weights by the total divided by the number of
  raked rows, and the rows left out of the raking keep their weight of 1 on
  top. With group targets as well, each group is scaled to its share of the
  total, the rows left out of the raking included.
- The cap applies to the raked weights, before any scaling to a total.

### Differences from weightipy

- The cap is exact by default (see above).
- A category with a target above 0 but no row to rake makes weighting raise
  `EmptyCategoryError`, before any raking (see "Empty categories"). weightipy
  skips the category and keeps the targets of the others: its weights then add
  up to less than the number of rows (700 instead of 1000 with `total: 1000`
  and an empty category at 30%), to a total that depends on which variable is
  raked last.
- `validate` looks for the categories without a row among the rows that would
  be raked. weightipy looks in every row of the group.
- Filters are hashes or blocks, not pandas query strings.
- A group without a filter holds every row, also next to filtered groups.
  weightipy then drops the weights of the rows outside the filtered groups.
- A group with no row to rake raises `NoCompleteRowsError`, and group targets
  that miss a group or meet overlapping groups raise
  `InvalidGroupTargetsError`. weightipy fails with pandas errors.
- Group targets must add up to 100 or to 1. weightipy takes any shares, and
  reads them as fractions when all are under 1.
- `convcrit` is honoured. weightipy accepts it but always uses 0.01.
- Schemes with a single variable produce a summary. weightipy fails to build
  its report for them with pandas 3.
- When no row is complete, Counterweight raises `NoCompleteRowsError`.
  weightipy fails with a numpy error when a cap is set.
- The summary is an object with readers, and says whether raking converged.
  weightipy returns a pandas Series and prints convergence warnings.
- With a `total`, a raked weight of exactly 1 is scaled like the others, and a
  row in no group stays without a weight. weightipy takes any weight of 1 for a
  row that was not raked and leaves it out, so a sample already on target gets
  no weights at all, and it gives a weight of 1 to the rows in no group.
- A negative `total` raises `ArgumentError`. weightipy ignores it.
- Targets and schemes are built from arrays of hashes, not from pandas
  dataframes, and a scheme built without a name has none. weightipy gives it a
  random one.
- Variable names keep their type in the targets derived from a table of
  totals. weightipy turns them into strings.
- A segment derived from a column of whole numbers is named `"1"`. weightipy
  names it `"1.0"` when the column also holds a missing value, which makes
  pandas read it as floats. The rows of the segment and their weights are the
  same.
- Validation checks each group on the rows of its filter. weightipy checks
  every group against all the rows.
- An empty group is an error, since weighting it raises, and its target
  columns are still looked for. weightipy warns of it and checks nothing more.
- Validation compares categories as raking does, so `1` and `1.0` are the same
  category and `1` and `'1'` are not. weightipy compares them as strings.
- `validate!` raises `ValidationError`, and `validate` returns issues as
  objects. weightipy raises `ValueError` and returns a pandas dataframe.
- Sums are Ruby's `Array#sum`, where weightipy goes through numpy's, pandas'
  and Python's, which each round in their own way. The weights differ in their
  last digits only, but raking can stop a few passes earlier or later, so
  `iterations` is not weightipy's count.
- Raking also stops once the weights have settled, when a pass changes them
  by less than 1e-14 per row. weightipy has no such rule: where the targets
  keep one weight shrinking towards 0, with or without a cap, the rounding of
  its sums decides whether it stops after some tens of passes or runs to
  `max_iterations` and warns that it did not converge. There, `iterations`
  and `converged?` can differ widely from weightipy's, `min_weight` is a
  different near-zero number, and `weight_ratio`, which divides by it, is not
  comparable.
- Weights are always Floats, whatever the type of the numbers given
  (`BigDecimal`, `Rational`).

## Development

```
bundle install
bundle exec rake        # specs and RuboCop
bundle exec rake fixtures   # regenerate the reference cases (needs uv)
```

The specs measure line and branch coverage with SimpleCov; CI fails under 100%.
The report is written to `coverage/index.html`.

The reference cases in `spec/fixtures` are produced by
`script/generate_fixtures.py`, which runs weightipy on synthetic, seeded data.

## Licence

MIT. See [LICENSE](LICENSE), which also carries the notice of the original work.
