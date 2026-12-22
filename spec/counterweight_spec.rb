RSpec.describe Counterweight do
  describe '.weighting_efficiency' do
    it 'is 100 when all weights are equal' do
      expect(described_class.weighting_efficiency([1.0, 1.0, 1.0])).to eq(100.0)
    end

    it 'drops as weights spread out' do
      expect(described_class.weighting_efficiency([0.5, 1.5])).to eq(80.0)
    end

    it 'leaves out the rows without a weight' do
      expect(described_class.weighting_efficiency([0.5, nil, 1.5])).to eq(80.0)
    end
  end
end
