RSpec.describe Counterweight::Group do
  let(:targets) { { age: { 'young' => 50, 'old' => 50 } } }

  def filter_of(filter)
    described_class.new('group', targets:, filter:).filter
  end

  it 'keeps one code as a list of one' do
    expect(filter_of({ gender: 'm' })).to eq(gender: ['m'])
  end

  it 'keeps a nil code, which stands for a missing answer' do
    expect(filter_of({ gender: nil })).to eq(gender: [nil])
  end

  it 'reads NaN as a missing answer' do
    expect(filter_of({ gender: [Float::NAN, 'm'] })).to eq(gender: [nil, 'm'])
  end

  it 'reads an integral float as its integer, once' do
    expect(filter_of({ wave: [1.0, 1, 2] })).to eq(wave: [1, 2])
  end

  it 'takes an empty list as matching nothing' do
    expect(filter_of({ gender: [] })).to eq(gender: [])
  end

  it 'leaves a callable filter as it is' do
    callable = ->(row) { row[:gender] == 'm' }

    expect(filter_of(callable)).to be(callable)
  end
end
