require 'simplecov'

SimpleCov.start do
  enable_coverage :branch
  add_filter '/spec/'
  # Not enforced locally, where a run often covers a few spec files only.
  minimum_coverage line: 100, branch: 100 if ENV['CI']
end

RSpec::Matchers.define_negated_matcher :not_change, :change

require 'json'
require 'counterweight'
require_relative 'support/close_to'
require_relative 'support/fixture_scheme'

RSpec.configure do |config|
  config.disable_monkey_patching!
  config.include CloseTo
  config.order = :random
  Kernel.srand config.seed
end
