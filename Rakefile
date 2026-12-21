require 'bundler/gem_tasks'
require 'rspec/core/rake_task'
require 'rubocop/rake_task'

RSpec::Core::RakeTask.new(:spec)
RuboCop::RakeTask.new(:cop)

task default: %i[spec cop]

desc 'Regenerate the reference fixtures from weightipy (needs uv)'
task :fixtures do
  sh 'uv run --no-project --python 3.13 --with weightipy==0.4.2 script/generate_fixtures.py'
end
