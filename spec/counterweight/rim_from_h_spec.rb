RSpec.describe Counterweight::Rim, '.from_h' do
  let(:rows) do
    [%w[north m], %w[north m], %w[north f], %w[south m], %w[south f], %w[south f], %w[south f], [nil, 'm']]
      .map { |region, gender| { region:, gender: } }
  end

  it 'takes counts as well as shares' do
    scheme = described_class.from_h({ gender: { 'm' => 3, 'f' => 1 } })

    expect(scheme.groups['global_group'].targets).to eq([[:gender, { 'm' => 75.0, 'f' => 25.0 }]])
  end

  it 'takes the name and the settings of a scheme' do
    scheme = described_class.from_h({ gender: { 'm' => 3, 'f' => 1 } }, 'wave 1', cap: 3, total: 500)

    expect([scheme.name, scheme.cap, scheme.total]).to eq(['wave 1', 3, 500])
  end

  it 'adds up whole numbers and floats as Python does' do
    scheme = described_class.from_h({ gender: { 'm' => 4821, 'f' => 5179.37, 'x' => 12.81, 'y' => 7 } })

    expect(scheme.groups['global_group'].targets.dig(0, 1, 'm')).to eq(4821 / 10_020.179999999998 * 100)
  end

  it 'refuses targets that add up to zero' do
    expect { described_class.from_h({ gender: { 'm' => 0, 'f' => 0 } }) }
      .to raise_error(Counterweight::InvalidTargetsError, /"gender" add up to zero/)
  end

  context 'with segments' do
    subject(:scheme) { described_class.from_h(targets) }

    let(:targets) do
      { segment_by: :region, segment_targets: { 'north' => 1, 'south' => 3 },
        segments: { 'north' => { gender: { 'm' => 1, 'f' => 1 } }, 'south' => { gender: { 'm' => 1, 'f' => 3 } } } }
    end

    it 'makes a group of each segment' do
      expect(scheme.groups.transform_values(&:filter))
        .to eq('north' => { region: ['north', :north] }, 'south' => { region: ['south', :south] })
    end

    it 'weights each segment to its targets and to its share' do
      expect(scheme.weight(rows).weights).to eq([0.4375, 0.4375, 0.875, 1.3125, 1.3125, 1.3125, 1.3125, nil])
    end

    it 'takes the keys of the hash as strings too' do
      with_strings = described_class.from_h(targets.transform_keys(&:to_s))

      expect(with_strings.weight(rows).weights).to eq(scheme.weight(rows).weights)
    end

    it 'holds in a segment named after a number the rows coded with that number' do
      men = { gender: { 'm' => 1 } }
      scheme = described_class.from_h({ segment_by: :wave, segment_targets: { '1' => 1, 'b' => 1 },
                                        segments: { '1' => men, 'b' => men } })
      rows = [1, '1', 'b', 2].map { { wave: it, gender: 'm' } }

      expect(scheme.weight(rows).weights).to eq([0.75, 0.75, 1.5, nil])
    end

    it 'refuses segment targets that add up to zero, or are absent' do
      [{ 'north' => 0, 'south' => 0 }, nil].each do |sizes|
        expect { described_class.from_h(targets.merge(segment_targets: sizes)) }
          .to raise_error(Counterweight::InvalidGroupTargetsError, /zero/)
      end
    end
  end

  describe '.from_rows' do
    let(:census) { [['m', 49], ['f', 51]].map { |gender, n| { gender:, n: } } }

    it 'derives the targets from reference rows' do
      scheme = described_class.from_rows(census, columns: [:gender], frequency: :n, cap: 5)

      expect(scheme.weight(rows).weights.first(3)).to eq([0.98, 0.98, 1.02])
    end

    it 'matches the segments of a column coded with symbols' do
      census = [[:north, 'm', 1], [:north, 'f', 1], [:south, 'm', 1], [:south, 'f', 5]]
               .map { |region, gender, n| { region:, gender:, n: } }
      scheme = described_class.from_rows(census, columns: [:gender], frequency: :n, segment_by: :region)

      expect(scheme.weight(census).weights.map { it.round(9) }).to eq([0.5, 0.5, 0.5, 2.5])
    end

    it 'derives them for each segment' do
      census = [['north', 'm', 1], ['north', 'f', 1], ['south', 'm', 1], ['south', 'f', 5]]
               .map { |region, gender, n| { region:, gender:, n: } }
      scheme = described_class.from_rows(census, 'census', columns: [:gender], frequency: :n, segment_by: :region)

      expect(scheme.group_targets).to eq('north' => 25.0, 'south' => 75.0)
    end
  end

  describe '.from_long_rows' do
    it 'derives the targets from a table of totals' do
      table = [['m', 49], ['f', 51]].map { |category, value| { variable: :gender, category:, value: } }
      scheme = described_class.from_long_rows(table, 'table', variable: :variable, category: :category, value: :value)

      expect(scheme.groups['global_group'].targets).to eq([[:gender, { 'm' => 49.0, 'f' => 51.0 }]])
    end
  end
end
