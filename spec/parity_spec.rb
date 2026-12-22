# Every fixture holds an input and what weightipy returned for it
# (see script/generate_fixtures.py). Numbers are compared within
# CloseTo::TOLERANCE. A fixture with a counterweight_error is a case
# weightipy weights and Counterweight refuses: only the error is checked.
RSpec.describe 'Parity with weightipy' do # rubocop:disable RSpec/DescribeClass
  report_readers = {
    'Total: unweighted' => :unweighted_total,
    'Total: weighted' => :weighted_total,
    'Weighting efficiency' => :efficiency,
    'Minimum weight factor' => :min_weight,
    'Maximum weight factor' => :max_weight,
    'Weight factor ratio' => :weight_ratio
  }
  errors = {
    'invalid_targets' => Counterweight::InvalidTargetsError,
    'invalid_cap' => Counterweight::InvalidCapError,
    'no_complete_rows' => Counterweight::NoCompleteRowsError,
    'invalid_group_targets' => Counterweight::InvalidGroupTargetsError,
    'empty_category' => Counterweight::EmptyCategoryError
  }
  fixtures = Dir[File.join(__dir__, 'fixtures', '*.json')].map { JSON.load_file(it) }

  it 'compares against weightipy 0.4.2 only' do
    expect(fixtures.map { it['weightipy_version'] }.uniq).to eq(['0.4.2'])
  end

  fixtures.each do |fixture|
    expected = fixture['expected']

    context "with #{fixture['name']}" do
      subject(:result) { Counterweight.weight(fixture['rows'], scheme) }

      let(:scheme) { FixtureScheme.build(fixture) }

      if fixture['counterweight_error']
        it 'raises where weightipy returns weights' do
          expect { result }.to raise_error(errors.fetch(fixture['counterweight_error']))
        end

        next
      end

      if expected['error']
        it 'raises as weightipy does' do
          expect { result }.to raise_error(errors.fetch(expected['error']))
        end
      else
        it 'returns the same weights' do
          expect(result.weights).to match(close_to(expected['weights']))
        end
      end

      if expected['targets']
        it 'derives the same targets from the reference data' do
          expect(FixtureScheme.from_reference(Counterweight::Targets, fixture))
            .to match(close_to(FixtureScheme.targets(expected['targets'])))
        end
      end

      expected['report']&.each do |group, figures|
        # Not the number of raking passes: once the weights have settled, the
        # last bits of a sum decide whether one more pass runs. Nor the ratio
        # of the largest weight to the smallest where a cap has driven the
        # smallest to 0, give or take the tolerance.
        readers = report_readers
        readers = readers.except('Weight factor ratio') if figures['Minimum weight factor'] < CloseTo::TOLERANCE

        it "returns the same report for the group #{group}" do
          summary = result.report.fetch(group)

          expect(readers.transform_values { summary.public_send(it) }).to match(close_to(figures.slice(*readers.keys)))
        end
      end
    end
  end
end
