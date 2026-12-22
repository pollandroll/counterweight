RSpec.describe Counterweight::Result do
  let(:summary) { instance_double(Counterweight::Summary) }

  it 'gives the summary of a single group' do
    expect(described_class.new(weights: [], report: { 'all' => summary }).summary).to be(summary)
  end

  it 'refuses to pick a summary among several groups' do
    result = described_class.new(weights: [], report: { 'a' => summary, 'b' => summary })
    expect { result.summary }.to raise_error(Counterweight::Error, /several groups/)
  end

  describe '#weights_by' do
    let(:rows) do
      [
        { interview_id: 501, gender: 'male' },
        { interview_id: 502, gender: 'female' },
        { interview_id: 503, gender: 'male' },
        { interview_id: 504, gender: 'female' }
      ]
    end
    let(:scheme) { Counterweight::Rim.new.set_targets({ gender: { 'male' => 40, 'female' => 60 } }) }

    it 'keys each weight by the value of the column on its row' do
      result = scheme.weight(rows)

      expect(result.weights_by(:interview_id)).to eq([501, 502, 503, 504].zip(result.weights).to_h)
    end

    it 'follows the keys of the rows, strings included' do
      result = scheme.weight(rows.map { { 'id' => it[:interview_id].to_s, gender: it[:gender] } })

      expect(result.weights_by('id').keys).to eq(%w[501 502 503 504])
    end

    it 'keeps the rows as they were weighted when the array given changes afterwards' do
      result = scheme.weight(rows)
      rows.reverse!

      expect(result.weights_by(:interview_id)).to eq([501, 502, 503, 504].zip(result.weights).to_h)
    end

    it 'keeps a row in no group, with a weight of nil' do
      grouped = Counterweight::Rim.new
      grouped.add_group('men', filter: { gender: 'male' }, targets: { gender: { 'male' => 100 } })

      expect(grouped.weight(rows).weights_by(:interview_id)).to eq({ 501 => 1.0, 502 => nil, 503 => 1.0, 504 => nil })
    end

    it 'leaves the weights as an array' do
      expect(scheme.weight(rows).weights).to eq([0.8, 1.2, 0.8, 1.2])
    end

    it 'refuses a column that a row has no value for' do
      result = scheme.weight(rows + [{ gender: 'male' }])

      expect { result.weights_by(:interview_id) }
        .to raise_error(Counterweight::InvalidColumnError, 'The row at index 4 has no value for "interview_id".')
    end

    it 'refuses a column that is absent from the rows' do
      expect { scheme.weight(rows).weights_by(:id) }.to raise_error(Counterweight::InvalidColumnError, /index 0/)
    end

    it 'refuses a value held by several rows' do
      result = scheme.weight(rows + [{ interview_id: 502, gender: 'male' }])

      expect { result.weights_by(:interview_id) }
        .to raise_error(Counterweight::InvalidColumnError, 'Several rows hold 502 for "interview_id".')
    end

    it 'needs the rows, which a result built by hand may lack' do
      result = described_class.new(weights: [1.0], report: {})

      expect { result.weights_by(:id) }.to raise_error(Counterweight::Error, /does not hold the rows/)
    end
  end

  describe 'printing' do
    let(:rows) { [{ id: 1, gender: 'male' }, { id: 2, gender: 'female' }] }
    let(:result) { described_class.new(weights: [0.8, 1.2], report: {}, rows:) }

    it 'leaves the rows out of inspect' do
      expect(result.inspect).to eq('#<data Counterweight::Result weights=[0.8, 1.2], report={}>')
    end

    it 'leaves the rows out of to_s and of string interpolation' do
      expect([result.to_s, "#{result}"]).to all(eq(result.inspect)) # rubocop:disable Style/RedundantInterpolation
    end

    it 'leaves the rows out of pretty-printing, on one line or several' do
      require 'pp'
      printed = [result.pretty_inspect, PP.pp(result, +'', 20)]

      wrapped = "#<data Counterweight::Result\n weights=[0.8, 1.2],\n report={}>\n"

      expect(printed).to eq(["#{result.inspect}\n", wrapped])
    end

    it 'still gives the rows to who asks for them' do
      expect(result.rows.size).to eq(2)
    end
  end
end
