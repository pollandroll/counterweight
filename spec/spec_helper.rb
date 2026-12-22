RSpec::Matchers.define_negated_matcher :not_change, :change

require 'json'
require 'counterweight'

RSpec.configure do |config|
  config.disable_monkey_patching!
  config.order = :random
  Kernel.srand config.seed
end
