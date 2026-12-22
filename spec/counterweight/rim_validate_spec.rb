RSpec.describe Counterweight::Rim, '#validate' do
  subject(:issues) { scheme.validate(rows) }

  let(:scheme) { described_class.new.set_targets({ gender: { 'm' => 50, 'f' => 50 }, age: young_and_old }) }
  let(:young_and_old) { { 'young' => 50, 'old' => 50 } }
  let(:rows) { [%w[m young], %w[m old], %w[f young], %w[f old]].map { |gender, age| { gender:, age: } } }

  def found(issues = self.issues)
    issues.map { [it.group, it.variable, it.type, it.severity] }
  end

  it 'finds nothing in rows that fit the scheme' do
    expect(issues).to be_empty
  end

  it 'finds a column that no row has' do
    scheme.set_targets({ region: { 'north' => 100 } })

    expect(found).to eq([['_default_name_', :region, :missing_column, :error]])
  end

  it 'counts the rows without an answer' do
    rows.push({ gender: 'm', age: nil }, { gender: 'f' })

    expect(issues.map(&:to_s)).to eq(['[_default_name_] age: 2 rows have no answer.'])
  end

  it 'finds the categories with a target but no row' do
    rows.pop(2)

    expect(issues.map(&:to_h)).to eq(
      [{ group: '_default_name_', variable: :gender, type: :missing_in_rows, severity: :error,
         details: 'Categories with a target but no row to rake: "f".' }]
    )
  end

  it 'lets a category with a target of 0 have no row' do
    scheme.set_targets({ age: { 'young' => 50, 'old' => 50, 'ageless' => 0 } })

    expect(issues).to be_empty
  end

  it 'warns of the categories in the rows but without a target' do
    rows.push({ gender: 'x', age: 'old' }, { gender: 'x', age: 'young' })

    expect(issues.map { [it.severity, it.details] })
      .to eq([[:warning, 'Categories in the rows but without a target: "x".']])
  end

  it 'takes an integer code and its float for the same category' do
    scheme = described_class.new.set_targets({ wave: { 1 => 50, 2 => 50 } })

    expect(scheme.validate([{ wave: 1.0 }, { wave: 2 }])).to be_empty
  end

  context 'with groups' do
    let(:scheme) do
      described_class.new.add_group('men', filter: { gender: 'm' }, targets: { age: young_and_old })
                     .add_group('others', filter: { gender: 'x' }, targets: { age: young_and_old })
                     .add_group('women', targets: { age: young_and_old }) { it[:gender] == 'f' }
    end

    it 'checks each group on its own rows, and finds a group without any' do
      rows.delete_at(3)

      expect(found).to eq([['others', nil, :empty_group, :error], ['women', :age, :missing_in_rows, :error]])
    end

    it 'still looks for the columns of a group without rows' do
      scheme.add_group('others', filter: { gender: 'x' }, targets: { region: { 'north' => 100 } })

      expect(found).to eq([['others', nil, :empty_group, :error], ['others', :region, :missing_column, :error]])
    end

    it 'refuses what weighting would refuse' do
      expect { scheme.validate!(rows) }.to raise_error(Counterweight::ValidationError, /No row is in this group/)
    end

    it 'describes an issue about a whole group' do
      expect(issues.map(&:to_s)).to eq(['[others] No row is in this group.'])
    end
  end

  describe '#validate!' do
    it 'returns the warnings when there is no error' do
      rows << { gender: 'x', age: 'old' }

      expect(found(scheme.validate!(rows))).to eq([['_default_name_', :gender, :missing_in_scheme, :warning]])
    end

    context 'with an error' do
      before { rows[3] = { gender: 'x', age: nil } }

      it 'raises with the errors' do
        expect { scheme.validate!(rows) }.to raise_error(
          Counterweight::ValidationError, "Validation failed:\n[_default_name_] age: 1 row has no answer."
        )
      end

      it 'keeps every issue on the error' do
        expect { scheme.validate!(rows) }.to raise_error(having_attributes(issues: have_attributes(size: 2)))
      end
    end
  end
end
