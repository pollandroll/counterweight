# Builds what a fixture describes (see script/generate_fixtures.py), by the
# same road weightipy took: groups added one by one, a targets hash, or
# reference data to derive the targets from.
module FixtureScheme
  KEYWORDS = {
    'cols_weighting' => :columns, 'col_freq' => :frequency, 'col_filter' => :segment_by,
    'col_variable' => :variable, 'col_category' => :category, 'col_value' => :value
  }.freeze

  # Counterweight adds up with Array#sum where weightipy uses numpy's, pandas'
  # and Python's sums, so the two agree to a few units in the last place.
  TOLERANCE = 1e-12

  extend RSpec::Matchers

  module_function

  # A matcher for a value weightipy returned: numbers within TOLERANCE,
  # relative to their size, and everything else as it is, at any depth.
  def close_to(expected)
    case expected
    when Hash then expected.transform_values { close_to(it) }
    when Array then expected.map { close_to(it) }
    when Numeric then be_within(TOLERANCE * [1.0, expected.abs].max).of(expected)
    else expected
    end
  end

  # weightipy caps with a slack, so the scheme asks for the same.
  def build(fixture)
    options = { cap_slack: Counterweight::WEIGHTIPY_CAP_SLACK, **fixture['rim_params'].transform_keys(&:to_sym) }
    return from_reference(Counterweight::Rim, fixture, **options) if fixture['reference']
    return Counterweight::Rim.from_h(targets(fixture['scheme']), **options) if fixture['scheme']

    from_groups(fixture, Counterweight::Rim.new(**options))
  end

  def from_groups(fixture, scheme)
    fixture['groups'].each do |group|
      scheme.add_group(group['name'], targets: group['targets'].map { |column, shares| { column => shares.to_h } },
                                      filter: group['filter'])
    end
    scheme.group_targets = fixture['group_targets'] || {}
    scheme
  end

  # builder: Counterweight::Rim for the scheme, Counterweight::Targets for
  # its targets hash.
  def from_reference(builder, fixture, **)
    rows, arguments = fixture['reference'].values_at('rows', 'args')
    method = arguments.key?('col_variable') ? :from_long_rows : :from_rows
    builder.public_send(method, rows, **arguments.transform_keys(KEYWORDS), **)
  end

  # A targets hash from its fixture form, where every mapping is a list of
  # pairs. Whole floats become integers, as codes do in Counterweight.
  def targets(stored)
    distributions = lambda do |pairs|
      pairs.to_h { |column, shares| [column, shares.to_h { |code, share| [Counterweight::Raking.normalize(code), share] }] }
    end
    return distributions.call(stored['distributions']) if stored['distributions']

    { segment_by: stored['segment_by'], segment_targets: stored['segment_targets'].to_h,
      segments: stored['segments'].to_h { |segment, pairs| [segment, distributions.call(pairs)] } }
  end
end
