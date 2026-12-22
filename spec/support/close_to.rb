# Compares with what weightipy returned. Counterweight adds up with Array#sum
# where weightipy uses numpy's, pandas' and Python's sums, so the two agree to
# a few units in the last place.
module CloseTo
  TOLERANCE = 1e-12

  # A matcher for a value weightipy returned: numbers within TOLERANCE, taken
  # relative to those above 1, and everything else as it is, at any depth.
  def close_to(expected)
    case expected
    when Hash then expected.transform_values { close_to(it) }
    when Array then expected.map { close_to(it) }
    when Numeric then be_within(TOLERANCE * [1.0, expected.abs].max).of(expected)
    else expected
    end
  end
end
