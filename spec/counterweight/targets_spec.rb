RSpec.describe Counterweight::Targets do
  describe '.from_rows' do
    let(:rows) do
      [['north', 'm', 'young', 2], ['north', 'f', 'old', 3], ['south', 'm', 'old', 1.5], ['south', 'm', 'young', 0.25],
       ['south', 'f', nil, 4], [nil, 'f', 'old', 9], ['north', 'f', 'old', nil]]
        .map { |region, gender, age, n| { region:, gender:, age:, n: } }
    end

    it 'adds up the frequencies of each code, codes in order' do
      expect(described_class.from_rows(rows, columns: %i[gender age], frequency: :n).transform_values(&:to_a))
        .to eq(gender: [['f', 16], ['m', 3.75]], age: [['old', 13.5], ['young', 2.25]])
    end

    it 'derives the size and the targets of each segment, leaving out the rows in none' do
      expect(described_class.from_rows(rows, columns: %i[gender], frequency: :n, segment_by: :region)).to eq(
        segment_by: :region,
        segment_targets: { 'north' => 5, 'south' => 5.75 },
        segments: { 'north' => { gender: { 'f' => 3, 'm' => 2 } }, 'south' => { gender: { 'f' => 4, 'm' => 1.75 } } }
      )
    end

    it 'takes whole floats and integers for the same code' do
      rows = [{ wave: 1, n: 1 }, { wave: 1.0, n: 2 }, { wave: Float::NAN, n: 4 }]

      expect(described_class.from_rows(rows, columns: [:wave], frequency: :n)).to eq(wave: { 1 => 3 })
    end

    it 'keeps codes of several types in the order met' do
      rows = [{ wave: 'b', n: 1 }, { wave: 2, n: 1 }, { wave: 'a', n: 1 }]

      expect(described_class.from_rows(rows, columns: [:wave], frequency: :n)[:wave].keys).to eq(['b', 2, 'a'])
    end

    it 'does not lose the small frequencies next to a large one' do
      rows = [1e16, 1.0, 1.0].map { { code: 'a', n: it } }

      expect(described_class.from_rows(rows, columns: [:code], frequency: :n)).to eq(code: { 'a' => 1e16 + 2 })
    end
  end

  describe '.from_long_rows' do
    let(:rows) do
      [['north', :gender, 'm', 40], ['north', :gender, 'f', 60], ['north', :age, 'young', 30],
       ['south', :age, 'young', 10.5], ['south', :age, 'old', nil], ['south', :age, 'old', 20],
       ['south', :gender, 'm', 7]]
        .map { |region, variable, category, value| { region:, variable:, category:, value: } }
    end
    let(:columns) { { variable: :variable, category: :category, value: :value } }

    it 'reads one distribution per variable, the last row of a category winning' do
      expect(described_class.from_long_rows(rows, **columns))
        .to eq(gender: { 'm' => 7, 'f' => 60 }, age: { 'young' => 10.5, 'old' => 20 })
    end

    it 'sizes each segment by its first variable' do
      expect(described_class.from_long_rows(rows, segment_by: :region, **columns))
        .to include(segment_by: :region, segment_targets: { 'north' => 100, 'south' => 30.5 })
    end

    it 'reads the distributions of each segment' do
      north = { gender: { 'm' => 40, 'f' => 60 }, age: { 'young' => 30 } }
      south = { age: { 'young' => 10.5, 'old' => 20 }, gender: { 'm' => 7 } }

      expect(described_class.from_long_rows(rows, segment_by: :region, **columns)[:segments])
        .to eq('north' => north, 'south' => south)
    end
  end
end
