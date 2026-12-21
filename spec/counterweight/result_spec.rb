RSpec.describe Counterweight::Result do
  let(:summary) { instance_double(Counterweight::Summary) }

  it 'gives the summary of a single group' do
    expect(described_class.new(weights: [], report: { 'all' => summary }).summary).to be(summary)
  end

  it 'refuses to pick a summary among several groups' do
    result = described_class.new(weights: [], report: { 'a' => summary, 'b' => summary })
    expect { result.summary }.to raise_error(Counterweight::Error, /several groups/)
  end
end
