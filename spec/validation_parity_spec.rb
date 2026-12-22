# Every fixture holds rows, a scheme and the issues weightipy found in them
# (see script/generate_fixtures.py).
RSpec.describe 'Parity with weightipy on validation' do # rubocop:disable RSpec/DescribeClass
  types = {
    'Missing Column' => :missing_column,
    'NaN Values' => :missing_answers,
    'Missing in Data' => :missing_in_rows,
    'Missing in Scheme' => :missing_in_scheme
  }

  Dir[File.join(__dir__, 'fixtures', 'validation', '*.json')].map { JSON.load_file(it) }.each do |fixture|
    expected = fixture['expected']['issues'].map do |group, variable, type, severity|
      [group, variable, types.fetch(type), severity.downcase.to_sym]
    end

    it "finds the same issues with #{fixture['name']}" do
      issues = FixtureScheme.from_groups(fixture, Counterweight::Rim.new).validate(fixture['rows'])

      expect(issues.map { [it.group, it.variable, it.type, it.severity] }).to eq(expected)
    end
  end
end
