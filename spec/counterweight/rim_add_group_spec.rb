RSpec.describe Counterweight::Rim, '#add_group' do
  subject(:result) { scheme.weight(rows) }

  let(:scheme) do
    described_class.new.add_group('men', filter: { gender: 'm' }, targets: age)
                   .add_group('women', filter: { gender: 'f' }, targets: age)
  end
  let(:age) { { age: { 'young' => 50, 'old' => 50 } } }
  let(:rows) do
    [%w[m young], %w[m young], %w[m young], %w[m old], %w[f young], %w[f old], %w[f old], [nil, 'old']]
      .map { |gender, age| { gender:, age: } }
  end
  let(:men_and_women) { [2.0 / 3, 2.0 / 3, 2.0 / 3, 2.0, 1.5, 0.75, 0.75] }

  it 'rakes each group to its own targets, and leaves the rows in no group without a weight' do
    expect(result.weights).to eq([*men_and_women, nil])
  end

  it 'reports one summary per group' do
    expect(result.report.transform_values(&:unweighted_total)).to eq('men' => 4, 'women' => 3)
  end

  it 'has no single summary' do
    expect { result.summary }.to raise_error(Counterweight::Error, /several groups/)
  end

  it 'takes a filter as a block' do
    scheme = described_class.new.add_group('men', targets: age) { it[:gender] == 'm' }

    expect(scheme.weight(rows).weights).to eq([2.0 / 3, 2.0 / 3, 2.0 / 3, 2.0, nil, nil, nil, nil])
  end

  it 'takes a filter as anything that answers #call' do
    scheme = described_class.new.add_group('women', targets: age, filter: ->(row) { row[:gender] == 'f' })

    expect(scheme.weight(rows).weights.compact).to eq([1.5, 0.75, 0.75])
  end

  it 'takes several codes for a filter column, and several columns' do
    scheme = described_class.new.add_group('all', targets: age, filter: { gender: %w[m f], age: %w[young old] })

    expect(scheme.weight(rows).weights.count(&:nil?)).to eq(1)
  end

  it 'matches an integer code with its float' do
    scheme = described_class.new.add_group('first', targets: age, filter: { wave: 1 })
    rows = [{ wave: 1.0, age: 'young' }, { wave: 1, age: 'old' }, { wave: 2, age: 'old' }]

    expect(scheme.weight(rows).weights).to eq([1.0, 1.0, nil])
  end

  it 'matches a missing answer with a nil code, alone or in a list' do
    weights = [nil, [nil]].map do |code|
      described_class.new.add_group('unknown', targets: { age: { 'old' => 100 } }, filter: { gender: code })
                     .weight(rows).weights
    end

    expect(weights).to all(eq([*Array.new(7), 1.0]))
  end

  it 'matches a missing answer given as NaN' do
    scheme = described_class.new.add_group('unknown', targets: age, filter: { gender: nil })
    rows = [{ gender: Float::NAN, age: 'young' }, { gender: nil, age: 'old' }, { gender: 'm', age: 'old' }]

    expect(scheme.weight(rows).weights).to eq([1.0, 1.0, nil])
  end

  it 'matches a missing answer next to other codes' do
    scheme = described_class.new.add_group('not_women', targets: age, filter: { gender: ['m', nil] })

    expect(scheme.weight(rows).weights.map(&:nil?)).to eq([false, false, false, false, true, true, true, false])
  end

  it 'rejects a filter that is neither a hash nor callable' do
    expect { described_class.new.add_group('men', targets: age, filter: "gender == 'm'") }
      .to raise_error(ArgumentError)
  end

  it 'checks the targets of a group when it is added' do
    expect { described_class.new.add_group('men', targets: { age: { 'young' => 50, 'old' => 40 } }) }
      .to raise_error(Counterweight::InvalidTargetsError)
  end

  it 'names the group that has no row to rake' do
    scheme.add_group('other', filter: { gender: 'x' }, targets: age)

    expect { result }.to raise_error(Counterweight::NoCompleteRowsError, /"other"/)
  end

  it 'copies its groups when duplicated' do
    scheme.dup.add_group('other', filter: { gender: 'x' }, targets: age)

    expect(scheme.groups.keys).to eq(%w[men women])
  end

  it 'refuses to weight without targets' do
    expect { described_class.new.weight(rows) }.to raise_error(Counterweight::InvalidTargetsError)
  end

  context 'when a row is in two groups' do
    before { scheme.add_group('young', filter: { age: 'young' }, targets: { gender: { 'm' => 50, 'f' => 50 } }) }

    it 'gives it the weight of the last one' do
      expect(result.weights.values_at(0, 4)).to eq([2.0 / 3, 2.0])
    end

    it 'cannot scale the groups to targets' do
      scheme.group_targets = { 'men' => 40, 'women' => 30, 'young' => 30 }

      expect { result }.to raise_error(Counterweight::InvalidGroupTargetsError, /one group at most/)
    end
  end

  describe '#group_targets=' do
    before { scheme.group_targets = { 'men' => 30, 'women' => 70 } }

    it 'gives each group its share of the weighted total' do
      expect(result.report.transform_values { it.weighted_total.round(9) }).to eq('men' => 2.1, 'women' => 4.9)
    end

    it 'keeps the balance inside each group' do
      expect(result.weights.first(4).map { (it / result.weights.first).round(9) }).to eq([1.0, 1.0, 1.0, 3.0])
    end

    it 'reads shares that are all under 1 as fractions' do
      fractions = scheme.dup.tap { it.group_targets = { 'men' => 0.3, 'women' => 0.7 } }

      expect(fractions.weight(rows).weights).to eq(result.weights)
    end

    it 'reads back the shares as they were set' do
      expect(scheme.group_targets).to eq('men' => 30, 'women' => 70)
    end

    it 'keeps the shares it had when new ones are refused' do
      expect { scheme.group_targets = { 'men' => 30, 'women' => 30 } }
        .to raise_error(Counterweight::InvalidGroupTargetsError).and(not_change { scheme.group_targets })
    end

    it 'leaves the groups at their own size once the shares are emptied' do
      scheme.group_targets = {}

      expect(result.report.transform_values(&:weighted_total)).to eq('men' => 4.0, 'women' => 3.0)
    end

    it 'refuses shares that add up to neither 100 nor 1' do
      expect { scheme.group_targets = { 'men' => 30, 'women' => 30 } }
        .to raise_error(Counterweight::InvalidGroupTargetsError, /add up to 60/)
    end

    it 'needs a share for every group' do
      scheme.group_targets = { 'men' => 100 }

      expect { result }.to raise_error(Counterweight::InvalidGroupTargetsError, /every group/)
    end
  end
end
