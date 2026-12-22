RSpec.describe Counterweight::Rim, '#total' do
  subject(:result) { scheme.weight(rows) }

  let(:scheme) { described_class.new(total: 70).set_targets(age) }
  let(:age) { { age: { 'young' => 50, 'old' => 50 } } }
  let(:rows) do
    [%w[m young], %w[m young], %w[m young], %w[m old], %w[f young], %w[f old], %w[f old], ['f', nil]]
      .map { |gender, age| { gender:, age: } }
  end

  it 'scales the raked rows to the total, and leaves the others at 1' do
    expect(result.weights).to eq([8.75, 8.75, 8.75, 35.0 / 3, 8.75, 35.0 / 3, 35.0 / 3, 1.0])
  end

  it 'counts every row in the weighted total' do
    expect(result.summary.weighted_total).to be_within(1e-9).of(71)
  end

  it 'reports the weights as raked, before scaling' do
    expect(result.summary.to_h).to include(min_weight: 0.875, max_weight: 3.5 / 3)
  end

  it 'scales a raked row whose weight is 1 like the others' do
    rows = [{ age: 'young' }, { age: 'old' }]

    expect(scheme.weight(rows).weights).to eq([35.0, 35.0])
  end

  it 'leaves the rows in no group without a weight' do
    scheme = described_class.new(total: 40).add_group('men', filter: { gender: 'm' }, targets: age)

    expect(scheme.weight(rows).weights.map { it&.round(6) }).to eq([6.666667, 6.666667, 6.666667, 20.0, *Array.new(4)])
  end

  it 'falls short of the total by the share of a category nobody is in' do
    scheme.set_targets({ age: { 'young' => 35, 'old' => 35, 'ageless' => 30 } })

    expect(result.weights.compact.sum - 1).to be_within(1e-9).of(49)
  end

  it 'refuses a negative total' do
    expect { described_class.new(total: -1) }.to raise_error(ArgumentError, /negative/)
  end

  context 'with group targets' do
    let(:scheme) do
      described_class.new(total: 70).add_group('men', filter: { gender: 'm' }, targets: age)
                     .add_group('women', filter: { gender: 'f' }, targets: age)
                     .tap { it.group_targets = { 'men' => 30, 'women' => 70 } }
    end

    it 'gives each group its share of the total, unraked rows included' do
      expect(result.report.transform_values { it.weighted_total.round(9) }).to eq('men' => 21.0, 'women' => 49.0)
    end
  end
end
