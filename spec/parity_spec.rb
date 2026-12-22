# Every fixture holds an input and what weightipy returned for it
# (see script/generate_fixtures.py). weightipy caps with a slack, so the scheme
# asks for the same.
RSpec.describe 'Parity with weightipy' do # rubocop:disable RSpec/DescribeClass
  report_readers = {
    'Total: unweighted' => :unweighted_total,
    'Total: weighted' => :weighted_total,
    'Weighting efficiency' => :efficiency,
    'Iterations required' => :iterations,
    'Minimum weight factor' => :min_weight,
    'Maximum weight factor' => :max_weight,
    'Weight factor ratio' => :weight_ratio
  }
  errors = {
    'invalid_targets' => Counterweight::InvalidTargetsError,
    'invalid_cap' => Counterweight::InvalidCapError,
    'no_complete_rows' => Counterweight::NoCompleteRowsError,
    'invalid_group_targets' => Counterweight::InvalidGroupTargetsError
  }
  tolerance = 1e-9

  fixtures = Dir[File.join(__dir__, 'fixtures', '*.json')].map { JSON.load_file(it) }

  it 'compares against weightipy 0.4.2 only' do
    expect(fixtures.map { it['weightipy_version'] }.uniq).to eq(['0.4.2'])
  end

  fixtures.each do |fixture|
    expected = fixture['expected']

    context "with #{fixture['name']}" do
      subject(:result) { Counterweight.weight(fixture['rows'], scheme) }

      let(:scheme) do
        params = fixture['rim_params'].transform_keys(&:to_sym)
        scheme = Counterweight::Rim.new(cap_slack: Counterweight::WEIGHTIPY_CAP_SLACK, **params)
        fixture['groups'].each do |group|
          targets = group['targets'].map { |column, shares| { column => shares.to_h } }
          scheme.add_group(group['name'], targets:, filter: group['filter'])
        end
        scheme.group_targets(fixture['group_targets']) if fixture['group_targets']
        scheme
      end

      if expected['error']
        it 'raises as weightipy does' do
          expect { result }.to raise_error(errors.fetch(expected['error']))
        end
      else
        it 'returns the same weights, to the last bit' do
          expect(result.weights).to eq(expected['weights'])
        end
      end

      expected['report']&.each do |group, figures|
        it "returns the same report for the group #{group}" do
          summary = result.report.fetch(group)
          figures.each do |label, reference|
            actual = summary.public_send(report_readers.fetch(label))
            expect(actual).to be_within(tolerance * [1.0, reference.abs].max).of(reference), label
          end
        end
      end
    end
  end
end
