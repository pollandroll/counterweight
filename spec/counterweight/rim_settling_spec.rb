RSpec.describe Counterweight::Rim do
  # Targets that push one weight towards 0 without end: every pass cuts the
  # change in weights, down to the rounding of the sums.
  context 'when the targets drive a weight towards 0' do
    subject(:summary) { described_class.new.set_targets(targets).weight(rows).summary }

    let(:rng) { Random.new(18) }
    let(:codes) { Array.new(2) { (1..rng.rand(2..5)).to_a } }
    let(:skew) { codes.map { |list| list.map { (rng.rand**2) + 0.02 } } }
    let(:rows) { Array.new(200) { codes.each_index.to_h { |variable| ["v#{variable}", draw(variable)] } } }
    let(:targets) do
      codes.each_with_index.map do |list, variable|
        raw = list.map { rng.rand + 0.05 }
        { "v#{variable}" => list.zip(raw.map { it / raw.sum * 100 }).to_h }
      end
    end

    def draw(variable)
      pick = rng.rand * skew[variable].sum
      codes[variable].zip(skew[variable]).find { |_, share| (pick -= share) <= 0 }&.first || codes[variable].last
    end

    # In the order the random numbers are drawn.
    before { [codes, skew, rows, targets] }

    it 'stops once the weights have settled' do
      expect(summary.iterations).to be < 100
    end

    it 'reports that it converged' do
      expect(summary).to be_converged
    end
  end
end
