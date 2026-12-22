RSpec.describe Counterweight::Rim, '#set_targets' do
  let(:age) { { age: { 'young' => 50, 'old' => 50 } } }
  let(:older) { { age: { 'young' => 25, 'old' => 75 } } }
  let(:unbalanced) { { age: { 'young' => 50, 'old' => 40 } } }
  let(:rows) do
    [%w[m young], %w[m young], %w[m young], %w[m old], %w[f young], %w[f old], %w[f old], [nil, 'old']]
      .map { |gender, age| { gender:, age: } }
  end

  context 'with a scheme that has one group' do
    subject(:scheme) { described_class.new.add_group('men', filter: { gender: 'm' }, targets: age) }

    it 'replaces its targets and keeps its name and filter' do
      scheme.set_targets(older)

      expect(scheme.weight(rows).weights).to eq([1.0 / 3, 1.0 / 3, 1.0 / 3, 3.0, nil, nil, nil, nil])
    end

    it 'renames it, keeping its filter' do
      scheme.set_targets(age, group_name: 'males')

      expect(scheme.groups.transform_values(&:filter)).to eq('males' => { gender: ['m'] })
    end

    it 'keeps it as it was when the new targets are refused' do
      expect { scheme.set_targets(unbalanced, group_name: 'males') }
        .to raise_error(Counterweight::InvalidTargetsError)
        .and(not_change { scheme.groups.transform_values(&:targets) })
    end

    it 'can still weight after a refusal' do
      expect { scheme.set_targets(unbalanced) }.to raise_error(Counterweight::InvalidTargetsError)
        .and(not_change { scheme.weight(rows).weights })
    end
  end

  context 'with a scheme that has several groups' do
    subject(:scheme) do
      described_class.new.add_group('men', filter: { gender: 'm' }, targets: age)
                     .add_group('young', filter: { age: 'young' }, targets: { gender: { 'm' => 25, 'f' => 75 } })
                     .add_group('women', filter: { gender: 'f' }, targets: age)
    end

    it 'replaces the targets of the group named and keeps its filter' do
      scheme.set_targets(older, group_name: 'men')

      expect(scheme.weight(rows).weights.values_at(3, 5)).to eq([3.0, 0.75])
    end

    it 'keeps the order of the groups' do
      expect { scheme.set_targets(older, group_name: 'men') }.not_to(change { scheme.groups.keys })
    end

    it 'leaves the weights alone when the targets are the same, as a row in several groups takes the last' do
      expect { scheme.set_targets(age, group_name: 'men') }.not_to(change { scheme.weight(rows).weights })
    end

    it 'keeps the report in the same order' do
      expect { scheme.set_targets(age, group_name: 'men') }.not_to(change { scheme.weight(rows).report.keys })
    end

    it 'keeps every group when the new targets are refused' do
      expect { scheme.set_targets(unbalanced, group_name: 'men') }
        .to raise_error(Counterweight::InvalidTargetsError)
        .and(not_change { scheme.weight(rows).weights })
    end

    it 'needs the name of a group' do
      expect { scheme.set_targets(age) }.to raise_error(ArgumentError, /several groups/)
    end

    it 'keeps every group when the name is unknown' do
      expect { scheme.set_targets(age, group_name: 'other') }
        .to raise_error(ArgumentError).and(not_change { scheme.groups.keys })
    end
  end

  context 'with a scheme that has no group yet' do
    subject(:scheme) { described_class.new }

    it 'creates the default group' do
      expect(scheme.set_targets(age).groups.keys).to eq([described_class::DEFAULT_GROUP])
    end

    it 'names the group when given a name' do
      expect(scheme.set_targets(age).set_targets(age, group_name: 'everyone').groups.keys).to eq(['everyone'])
    end
  end
end
