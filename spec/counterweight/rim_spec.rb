RSpec.describe Counterweight::Rim do
  subject(:result) { scheme.weight(rows) }

  let(:scheme) { described_class.new(cap:).set_targets(targets) }
  let(:cap) { 0 }
  let(:targets) { { gender: { 'm' => 50, 'f' => 50 } } }
  let(:rows) { [{ gender: 'm' }, { gender: 'm' }, { gender: 'm' }, { gender: 'f' }] }

  it 'weights each row so that the sample meets the targets' do
    expect(result.weights).to eq([2.0 / 3, 2.0 / 3, 2.0 / 3, 2.0])
  end

  it 'has no name unless given one' do
    expect([described_class.new.name, described_class.new('wave 3').name]).to eq([nil, 'wave 3'])
  end

  it 'reports under the default group name' do
    expect(result.report.keys).to eq([described_class::DEFAULT_GROUP])
  end

  it 'reports the summary of the raking' do
    expect(result.summary).to have_attributes(
      unweighted_total: 4, weighted_total: 4.0, min_weight: 2.0 / 3, max_weight: 2.0, weight_ratio: 3.0,
      efficiency: 75.0, converged?: true
    )
  end

  context 'with a group name' do
    let(:scheme) { described_class.new.set_targets(targets, group_name: 'all') }

    it 'reports under that name' do
      expect(result.report.keys).to eq(['all'])
    end
  end

  context 'with targets given as an array of hashes' do
    let(:targets) { [{ gender: { 'm' => 50, 'f' => 50 } }, { age: { 1 => 25, 2 => 75 } }] }
    let(:rows) { [{ gender: 'm', age: 1 }, { gender: 'm', age: 2 }, { gender: 'f', age: 1 }, { gender: 'f', age: 2 }] }

    it 'rakes on every variable' do
      expect(result.weights).to eq([0.5, 1.5, 0.5, 1.5])
    end
  end

  context 'when a row misses an answer' do
    let(:rows) { [{ gender: 'm' }, { gender: nil }, { gender: 'f' }, { gender: Float::NAN }, {}] }

    it 'gives that row a weight of 1' do
      expect(result.weights).to eq([1.0, 1.0, 1.0, 1.0, 1.0])
    end

    it 'counts every row in the totals' do
      expect(result.summary).to have_attributes(unweighted_total: 5, weighted_total: 5.0)
    end
  end

  context 'when a code is a whole float' do
    let(:targets) { { gender: { 1 => 50, 2 => 50 } } }
    let(:rows) { [{ gender: 1.0 }, { gender: 1.0 }, { gender: 1.0 }, { gender: 2.0 }] }

    it 'matches the integer code of the targets' do
      expect(result.weights).to eq([2.0 / 3, 2.0 / 3, 2.0 / 3, 2.0])
    end
  end

  context 'when a code is a float that is not whole' do
    let(:targets) { { score: { 1.5 => 50, 2.5 => 50 } } }
    let(:rows) { [{ score: 1.5 }, { score: 1.5 }, { score: 1.5 }, { score: 2.5 }] }

    it 'is matched as it is' do
      expect(result.weights).to eq([2.0 / 3, 2.0 / 3, 2.0 / 3, 2.0])
    end
  end

  context 'with a cap that no weight reaches' do
    let(:cap) { 5 }

    it 'changes nothing' do
      expect(result.weights).to eq([2.0 / 3, 2.0 / 3, 2.0 / 3, 2.0])
    end
  end

  context 'when no row has an answer for every target variable' do
    let(:rows) { [{ gender: nil }, { gender: Float::NAN }] }

    it 'raises without naming the default group' do
      expect { result }.to raise_error(Counterweight::NoCompleteRowsError, /every target variable\.\z/)
    end
  end

  context 'with a cap' do
    let(:cap) { 1.5 }
    let(:targets) { [{ gender: { 'm' => 50, 'f' => 50 } }, { age: { 1 => 50, 2 => 50 } }] }
    let(:rows) do
      { ['m', 1] => 12, ['m', 2] => 5, ['f', 1] => 2, ['f', 2] => 1 }.flat_map do |(gender, age), count|
        Array.new(count) { { gender:, age: } }
      end
    end

    it 'holds every weight to the cap exactly' do
      expect(result.weights.max).to eq(cap)
    end

    it 'keeps the weighted total equal to the number of rows' do
      expect(result.summary.weighted_total).to be_within(1e-9).of(rows.size)
    end

    it 'differs from the uncapped weights' do
      uncapped = described_class.new.set_targets(targets).weight(rows)
      expect(uncapped.weights.max).to be > cap
    end

    context 'with the slack of weightipy' do
      let(:scheme) do
        described_class.new(cap:, cap_slack: Counterweight::WEIGHTIPY_CAP_SLACK).set_targets(targets)
      end

      it 'lets weights exceed the cap by up to that slack' do # rubocop:disable RSpec/MultipleExpectations
        expect(result.weights.max).to be > cap
        expect(result.weights.max).to be <= cap + Counterweight::WEIGHTIPY_CAP_SLACK
      end
    end
  end

  context 'when raking stops at max_iterations' do
    let(:scheme) { described_class.new(max_iterations: 2).set_targets(targets) }
    let(:targets) { [{ gender: { 'm' => 50, 'f' => 50 } }, { age: { 1 => 50, 2 => 50 } }] }
    let(:rows) do
      [{ gender: 'm', age: 1 }, { gender: 'm', age: 1 }, { gender: 'm', age: 2 }, { gender: 'f', age: 1 },
       { gender: 'f', age: 2 }, { gender: 'f', age: 2 }, { gender: 'm', age: 1 }]
    end

    it 'reports that it did not converge' do
      expect(result.summary).not_to be_converged
    end
  end

  context 'when targets do not add up to 100' do
    let(:targets) { { gender: { 'm' => 50, 'f' => 40 } } }

    it 'raises, naming the variable' do
      expect { result }.to raise_error(Counterweight::InvalidTargetsError, /"gender" do not add up to 100/)
    end
  end

  context 'when no row has the target column' do
    let(:rows) { [{ sex: 'm' }] }

    it 'raises' do
      expect { result }.to raise_error(Counterweight::InvalidTargetsError, /"gender" not found/)
    end
  end

  context 'with a cap of 1 or less' do
    let(:cap) { 1 }

    it 'raises' do
      expect { result }.to raise_error(Counterweight::InvalidCapError)
    end
  end
end
