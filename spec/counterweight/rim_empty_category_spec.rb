# A category that has a target but no row to rake.
RSpec.describe Counterweight::Rim do
  subject(:result) { scheme.weight(rows) }

  let(:scheme) { described_class.new.set_targets(targets) }
  let(:gender) { { gender: { 'm' => 50, 'f' => 50 } } }
  let(:age) { { age: { 'young' => 30, 'middle' => 40, 'old' => 30 } } }
  let(:targets) { [gender, age] }
  let(:rows) do
    [%w[m young], %w[m young], %w[m middle], %w[m middle], %w[f young], %w[f middle], %w[f middle]]
      .map { |gender, age| { gender:, age: } }
  end

  # [group, variable, code] of each category the error lists.
  def refused(scheme = self.scheme)
    scheme.weight(rows)
    []
  rescue Counterweight::EmptyCategoryError => e
    e.categories.map(&:deconstruct)
  end

  it 'raises instead of weighting' do
    expect { result }.to raise_error(Counterweight::EmptyCategoryError, <<~MESSAGE.chomp)
      Categories with a target have no row to rake:
      [#{described_class::DEFAULT_GROUP}] age: "old"
      Rows without an answer for every target variable are not raked. Give each category a target of 0, or merge it with another.
    MESSAGE
  end

  it 'is a Counterweight::Error' do
    expect(Counterweight::EmptyCategoryError).to be < Counterweight::Error
  end

  it 'lists the category as data' do
    expect(refused).to eq([[described_class::DEFAULT_GROUP, :age, 'old']])
  end

  it 'raises when its variable is raked first' do
    expect(refused(described_class.new.set_targets([age, gender])).map(&:last)).to eq(['old'])
  end

  { 'a cap' => { cap: 2 }, 'a total' => { total: 1000 } }.each do |option, options|
    it "raises with #{option}" do
      expect(refused(described_class.new(**options).set_targets(targets)).map(&:last)).to eq(['old'])
    end
  end

  it 'has validation report the same category' do
    expect(scheme.validate(rows).map { [it.variable, it.type, it.severity, it.details] })
      .to eq([[:age, :missing_in_rows, :error, 'Categories with a target but no row to rake: "old".']])
  end

  context 'when the empty category has false for a code' do
    let(:gender) { { gender: { 'm' => 50, 'f' => 30, false => 20 } } }
    let(:age) { { age: { 'young' => 40, 'middle' => 60 } } }

    it 'raises for it' do
      expect(refused.map(&:last)).to eq([false])
    end

    it 'has validation report it' do
      expect(scheme.validate(rows).map(&:details)).to eq(['Categories with a target but no row to rake: false.'])
    end
  end

  context 'when several categories of several variables are empty' do
    let(:gender) { { gender: { 'm' => 40, 'f' => 40, 'x' => 20 } } }
    let(:age) { { age: { 'young' => 50, 'old' => 30, 80.0 => 20 } } }

    it 'lists them all, in the order of the targets, with codes as the targets hold them' do
      expect(refused.map { it.last(2) }).to eq([[:gender, 'x'], [:age, 'old'], [:age, 80]])
    end
  end

  context 'when categories are empty in several groups' do
    let(:scheme) do
      described_class.new.add_group('men', filter: { gender: 'm' }, targets: age)
                     .add_group('women', filter: { gender: 'f' }, targets: { age: { 'young' => 50, 'middle' => 50 } })
                     .add_group('all', targets: { age: { 'young' => 50, 'ancient' => 50 } })
    end

    it 'lists those of every group before raking any' do
      expect(refused).to eq([['men', :age, 'old'], ['all', :age, 'ancient']])
    end

    it 'names the groups in the message' do
      expect { result }.to raise_error(Counterweight::EmptyCategoryError, /\[men\] age: "old"\n\[all\] age: "ancient"/)
    end
  end

  context 'when the only rows in the category miss another answer' do
    let(:rows) { super() + [{ gender: nil, age: 'old' }] }

    it 'raises, since those rows are not raked' do
      expect(refused.map(&:last)).to eq(['old'])
    end

    it 'has validation agree' do
      expect(scheme.validate(rows).map { [it.variable, it.type] })
        .to eq([%i[gender missing_answers], %i[age missing_in_rows]])
    end
  end

  context 'when no row can be raked at all' do
    let(:rows) { [{ gender: nil, age: 'young' }, { gender: 'm', age: nil }] }

    it 'raises for that instead' do
      expect { result }.to raise_error(Counterweight::NoCompleteRowsError)
    end

    it 'has validation look for the categories in every row' do
      expect(scheme.validate(rows).map { [it.variable, it.type, it.details] }).to include(
        [:age, :missing_in_rows, 'Categories with a target but no row to rake: "middle", "old".']
      )
    end
  end

  context 'when the only categories with respondents have a target of 0' do
    let(:age) { { age: { 'young' => 0, 'middle' => 0, 'old' => 100 } } }

    it 'raises for the category that holds the whole target' do
      expect(refused.map(&:last)).to eq(['old'])
    end
  end

  context 'when the empty category has a target of 0' do
    let(:age) { { age: { 'young' => 30, 'middle' => 70, 'old' => 0 } } }

    it 'weights to the other targets, with a total equal to the number of rows' do
      expect(result.weights.sum).to be_within(1e-9).of(7)
    end

    it 'passes validation' do
      expect(scheme.validate(rows)).to be_empty
    end
  end
end
