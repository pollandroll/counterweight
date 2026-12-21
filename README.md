# Counterweight

RIM weighting (iterative raking) for survey data, in plain Ruby.

Counterweight computes one weight per respondent so that a sample matches known
population shares on several variables at once, such as gender, age and region.

It is a Ruby port of [weightipy](https://github.com/kaitumisuuringute-keskus/Weightipy)
0.4.2 and is checked against it: on every reference case, in its
weightipy-compatible mode, the weights are identical to the last bit.

> **Status: early.** This version covers a single group of targets with an
> optional weight cap. Filtered groups, group targets, scheme builders and
> validation from weightipy are not ported yet.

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

### Options

| Option | Default | Meaning |
|---|---|---|
| `cap:` | `0` | Maximum weight, strictly above 1. `0` means no cap. |
| `cap_slack:` | `0` | `0` holds every weight to the cap exactly. See below. |
| `max_iterations:` | `1000` | Upper bound on raking passes. |
| `convcrit:` | `0.01` | Raking stops once a pass no longer cuts the total change in weights by at least this share. |

### Summary

`result.summary` is a `Counterweight::Summary`. A scheme reports one summary per
group in `result.report`, a hash keyed by group name.

| Reader | Meaning |
|---|---|
| `unweighted_total` | Number of rows |
| `weighted_total` | Sum of the weights |
| `efficiency` | Kish's weighting efficiency, in percent |
| `iterations` | Raking passes run |
| `min_weight`, `max_weight` | Smallest and largest weight |
| `weight_ratio` | Largest weight divided by the smallest |
| `converged?` | `false` when raking stopped at `max_iterations` or stalled |

`summary.to_h` gives the stored values as a hash.

### The cap

With a cap, no weight ends above it. After each raking pass, the weights over
the cap are brought down to it and the weight taken off is shared among the
other rows, in proportion to their weights, so the weighted total is unchanged.

weightipy caps differently: it clamps, rescales every weight to a mean of 1 and
repeats, which approaches the cap without reaching it, so it stops within
0.0001 of it. With `cap: 4` its largest weight can be 4.0001. To reproduce
weightipy's weights exactly, ask for the same slack:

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
- A category with a target but no respondent is skipped, so the weights then
  add up to less than the number of rows.
- A target of 0 is treated as a tiny positive count, not as zero.
- A cap that the targets cannot be met under wins: the weights respect the cap
  and miss the targets.

### Differences from weightipy

- The cap is exact by default (see above).
- `convcrit` is honoured. weightipy accepts it but always uses 0.01.
- Schemes with a single variable produce a summary. weightipy fails to build
  its report for them with pandas 3.
- When no row is complete, Counterweight raises `NoCompleteRowsError`.
  weightipy fails with a numpy error when a cap is set.
- The summary is an object with readers, and says whether raking converged.
  weightipy returns a pandas Series and prints convergence warnings.

## Development

```
bundle install
bundle exec rake        # specs and RuboCop
bundle exec rake fixtures   # regenerate the reference cases (needs uv)
```

The reference cases in `spec/fixtures` are produced by
`script/generate_fixtures.py`, which runs weightipy on synthetic, seeded data.

## Licence

MIT. See [LICENSE](LICENSE), which also carries the notice of the original work.
