RSpec.describe Counterweight::Rim do
  subject(:summary) { scheme.weight(rows).summary }

  let(:scheme) { described_class.new(cap:).set_targets(targets) }
  let(:cap) { 0 }
  let(:targets) { { gender: { 'm' => 50, 'f' => 50 } } }
  let(:rows) { [{ gender: 'm' }, { gender: 'm' }, { gender: 'm' }, { gender: 'f' }] }

  def fit_values(*members)
    summary.fit.map { |entry| members.map { entry.public_send(it) } }
  end

  it 'reports each category against its target, before and after weighting' do
    expect(summary.fit.map(&:to_h)).to eq(
      [{ variable: :gender, code: 'm', target: 50.0, unweighted: 75.0, weighted: 50.0, gap: 0.0 },
       { variable: :gender, code: 'f', target: 50.0, unweighted: 25.0, weighted: 50.0, gap: 0.0 }]
    )
  end

  it 'is on target' do
    expect(summary).to have_attributes(max_gap: 0.0, raked_total: 4).and be_on_target(within: 0)
  end

  it 'leaves the acceptable gap to the caller' do
    expect { summary.on_target? }.to raise_error(ArgumentError, /within/)
  end

  it 'converts to plain values that survive JSON' do
    stored = JSON.parse(JSON.generate(summary.to_h))
    expect(stored['fit'].first).to eq(
      'variable' => 'gender', 'code' => 'm', 'target' => 50.0, 'unweighted' => 75.0, 'weighted' => 50.0, 'gap' => 0.0
    )
  end

  context 'when the cap keeps a category from its target' do
    let(:cap) { 4 }
    let(:targets) { { age: { 'young' => 30, 'old' => 70 } } }
    let(:rows) { [{ age: 'young' }] + Array.new(19) { { age: 'old' } } }

    it 'converges off target' do
      expect(summary).to be_converged.and have_attributes(max_gap: be_within(1e-9).of(10))
    end

    it 'signs the gap: negative for an under-represented category' do
      expect(fit_values(:code, :weighted, :gap)).to match(
        [['young', be_within(1e-9).of(20), be_within(1e-9).of(-10)],
         ['old', be_within(1e-9).of(80), be_within(1e-9).of(10)]]
      )
    end

    it 'is on target only within a gap that wide' do
      expect([summary.on_target?(within: 0.5), summary.on_target?(within: 10.5)]).to eq([false, true])
    end
  end

  context 'when a category with a target has no respondent' do
    let(:targets) { { region: { 'north' => 50, 'south' => 30, 'east' => 20 } } }
    let(:rows) { [{ region: 'north' }, { region: 'north' }, { region: 'south' }] }

    it 'reports it with shares of 0 and a gap of minus its target' do
      expect(summary.fit.last.to_h).to eq(
        variable: :region, code: 'east', target: 20.0, unweighted: 0.0, weighted: 0.0, gap: -20.0
      )
    end

    it 'shows the other categories taking its share' do
      expect(fit_values(:code, :weighted).first(2)).to match(
        [['north', be_within(1e-9).of(62.5)], ['south', be_within(1e-9).of(37.5)]]
      )
    end
  end

  context 'when targets contradict each other' do
    let(:targets) do
      [{ 'gender' => { 'm' => 60, 'f' => 40 } },
       { 'gender_age' => { 'm_young' => 20, 'm_old' => 20, 'f_young' => 30, 'f_old' => 30 } }]
    end
    let(:rows) do
      [%w[m m_young], %w[m m_young], %w[m m_old], %w[f f_young], %w[f f_old], %w[f f_old]]
        .map { |gender, gender_age| { 'gender' => gender, 'gender_age' => gender_age } }
    end

    it 'converges without a cap, every category filled, and misses the targets raked first' do
      expect(summary).to be_converged.and have_attributes(max_gap: be_within(1e-9).of(20))
    end

    it 'meets the targets of the variable raked last' do
      expect(fit_values(:variable, :gap).last(4)).to all(match(['gender_age', be_within(1e-9).of(0)]))
    end
  end

  context 'when variables and codes are strings that look like numbers' do
    let(:targets) { [{ '12' => { '345' => 50, '190_188' => 50 } }, { wave: { 680.0 => 40, 2.5 => 60 } }] }
    let(:rows) do
      [{ '12' => '345', wave: 680 }, { '12' => '190_188', wave: 2.5 }, { '12' => '345', wave: 2.5 }]
    end

    it 'gives them back as the targets hold them, whole floats alone becoming integers' do
      expect(fit_values(:variable, :code)).to eq([%w[12 345], %w[12 190_188], [:wave, 680], [:wave, 2.5]])
    end
  end

  context 'when the targets are not in the order of the rows' do
    let(:targets) { [{ b: { 2 => 50, 1 => 50 } }, { a: { 'z' => 50, 'y' => 50 } }] }
    let(:rows) { [{ a: 'y', b: 1 }, { a: 'z', b: 2 }] }

    it 'keeps the order of the targets' do
      expect(fit_values(:variable, :code)).to eq([[:b, 2], [:b, 1], [:a, 'z'], [:a, 'y']])
    end
  end

  context 'when rows miss an answer' do
    let(:rows) { [{ gender: 'm' }, { gender: 'f' }, { gender: nil }, { gender: nil }, {}] }

    it 'counts the rows that were raked apart from the rows of the group' do
      expect(summary).to have_attributes(unweighted_total: 5, raked_total: 2)
    end

    it 'leaves those rows out of the shares' do
      expect(fit_values(:unweighted, :weighted)).to eq([[50.0, 50.0], [50.0, 50.0]])
    end
  end

  context 'when raked rows are in a category without a target' do
    let(:rows) { [{ gender: 'm' }, { gender: 'm' }, { gender: 'f' }, { gender: 'other' }] }

    it 'has no entry for that category' do
      expect(fit_values(:code)).to eq([['m'], ['f']])
    end

    it 'counts its rows in the shares, which then fall short of the targets' do
      expect(fit_values(:unweighted, :weighted, :gap)).to eq([[50.0, 40.0, -10.0], [25.0, 40.0, -10.0]])
    end
  end

  context 'when a group has no targets' do
    let(:targets) { {} }

    it 'has nothing to miss, so is on target' do
      expect(summary).to have_attributes(fit: [], max_gap: 0.0).and be_on_target(within: 0)
    end
  end

  context 'with groups and a total' do
    subject(:report) { scheme.weight(rows).report }

    let(:scheme) do
      described_class.new(total: 1000)
                     .add_group('north', targets:, filter: { region: 'n' })
                     .add_group('south', targets: { gender: { 'm' => 20, 'f' => 80 } }, filter: { region: 's' })
    end
    let(:rows) do
      [%w[n m], %w[n m], %w[n f], %w[s m], %w[s f]].map { |region, gender| { region:, gender: } }
    end

    it 'reports the shares within each group, whatever the scaling' do
      shares = report.transform_values { |summary| summary.fit.map { [it.unweighted.round(2), it.weighted.round(2)] } }
      expect(shares).to eq('north' => [[66.67, 50.0], [33.33, 50.0]], 'south' => [[50.0, 20.0], [50.0, 80.0]])
    end
  end
end
