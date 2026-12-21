RSpec.describe Counterweight::PairwiseSum do
  cases = JSON.load_file(File.join(__dir__, '..', 'fixtures', 'numpy', 'sums.json'))

  it 'returns 0.0 for an empty array' do
    expect(described_class.sum([])).to eq(0.0)
  end

  cases.each do |reference|
    values = reference['values'].map { Float(it) }

    it "sums #{values.size} floats to the same bits as numpy" do
      expect(described_class.sum(values)).to eq(Float(reference['sum']))
    end
  end
end
