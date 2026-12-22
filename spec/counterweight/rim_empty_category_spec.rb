# A category that has a target but no respondent.
RSpec.describe Counterweight::Rim do
  subject(:result) { described_class.new.set_targets(targets).weight(rows) }

  let(:gender) { { gender: { 'm' => 50, 'f' => 50 } } }
  # Nobody is old: its 30% go to the two other ages, 3 parts to 4.
  let(:age) { { age: { 'young' => 30, 'middle' => 40, 'old' => 30 } } }
  let(:targets) { [gender, age] }
  let(:rows) do
    [%w[m young], %w[m young], %w[m young], %w[m middle], %w[m middle], %w[m middle],
     %w[f young], %w[f middle], %w[f middle], %w[f middle]].map { |gender, age| { gender:, age: } }
  end

  def weighted_share(column, code)
    weights = result.weights

    rows.each_index.select { rows[it][column] == code }.sum { weights[it] } / weights.sum * 100
  end

  it 'shares the target of an empty category among the other categories of the variable' do
    expect(%w[young middle].map { weighted_share(:age, it) })
      .to match([be_within(1e-6).of(300.0 / 7), be_within(1e-6).of(400.0 / 7)])
  end

  it 'still meets the targets of the other variables' do
    expect(weighted_share(:gender, 'm')).to be_within(1e-6).of(50)
  end

  it 'still measures the fit against the targets as given' do
    expect(result.summary.fit.last.to_h).to include(code: 'old', target: 30.0, weighted: 0.0, gap: -30.0)
  end

  [%w[last gender age], %w[first age gender]].each do |place, *order|
    context "when its variable is raked #{place}" do
      let(:targets) { order.map { { gender:, age: }.fetch(it.to_sym) } }

      it 'gives a weighted total equal to the number of rows' do
        expect(result.weights.sum).to be_within(1e-9).of(10)
      end

      it 'gives it with a cap as well' do
        result = described_class.new(cap: 1.2).set_targets(targets).weight(rows)

        expect([result.weights.sum, result.weights.max]).to match([be_within(1e-9).of(10), be <= 1.2])
      end

      it 'scales to the whole of a total' do
        result = described_class.new(total: 1000).set_targets(targets).weight(rows)

        expect(result.weights.sum).to be_within(1e-9).of(1000)
      end
    end
  end

  context 'when every category has a respondent' do
    let(:age) { { age: { 'young' => 40, 'middle' => 60 } } }

    it 'leaves the targets as they are' do
      expect(%w[young middle].map { weighted_share(:age, it) })
        .to match([be_within(1e-6).of(40), be_within(1e-6).of(60)])
    end
  end

  context 'when the only categories with respondents have a target of 0' do
    let(:targets) { [gender, { age: { 'young' => 0, 'middle' => 0, 'old' => 100 } }] }

    it 'raises instead of weighting' do
      expect { result }.to raise_error(
        Counterweight::InvalidTargetsError,
        'No category of the variable "age" has both a respondent and a target above 0.'
      )
    end
  end

  context 'when no category with a target has a respondent' do
    let(:targets) { [gender, { age: { 'old' => 60, 'ancient' => 40 } }] }

    it 'raises as well' do
      expect { result }.to raise_error(Counterweight::InvalidTargetsError, /variable "age"/)
    end
  end

  context 'when a category nobody is in has a target of 0' do
    let(:age) { { age: { 'young' => 30, 'middle' => 70, 'old' => 0 } } }

    it 'weights to the other targets' do
      expect(weighted_share(:age, 'young')).to be_within(1e-6).of(30)
    end
  end

  it 'is still an error for validation' do
    issues = described_class.new.set_targets(targets).validate(rows)

    expect(issues.map { [it.variable, it.type, it.severity] }).to eq([%i[age missing_in_rows error]])
  end
end
