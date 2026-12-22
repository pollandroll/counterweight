require 'bigdecimal'

RSpec.describe Counterweight::Rim do
  let(:rows) { [%w[n m], %w[n m], %w[n f], %w[s m], %w[s f], %w[s f], %w[n f]].map { |region, sex| { region:, sex: } } }

  context 'with reference counts as decimals' do
    subject(:weights) { scheme.weight(rows).weights }

    let(:scheme) { described_class.from_rows(reference, columns: [:sex], frequency: :n, segment_by: :region) }

    let(:reference) do
      [['n', 'm', '120.5'], ['n', 'f', '130.25'], ['s', 'm', '80.75'], ['s', 'f', '95.5']].map do |region, sex, count|
        { region:, sex:, n: BigDecimal(count) }
      end
    end

    it 'returns floats' do
      expect(weights).to all(be_a(Float))
    end
  end

  context 'with a cap and group targets as decimals' do
    subject(:weights) { scheme.weight(rows).weights }

    let(:scheme) do
      described_class.new(cap: BigDecimal('1.2')).tap do |scheme|
        scheme.add_group('n', filter: { region: 'n' }, targets: { sex: { 'm' => 20, 'f' => 80 } })
        scheme.add_group('s', filter: { region: 's' }, targets: { sex: { 'm' => 50, 'f' => 50 } })
        scheme.group_targets = { 'n' => BigDecimal('0.5'), 's' => BigDecimal('0.5') }
      end
    end

    it 'returns floats' do
      expect(weights).to all(be_a(Float))
    end
  end
end
