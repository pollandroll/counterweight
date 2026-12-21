require_relative 'lib/counterweight/version'

Gem::Specification.new do |spec|
  spec.name          = 'counterweight'
  spec.version       = Counterweight::VERSION
  spec.authors       = ['Thomas Naude-Filonnière', 'Maxime Lasserre', 'Julie Thomas']
  spec.summary       = 'RIM weighting (iterative raking) for survey data'
  spec.description   = <<~MSG
    Counterweight computes survey weights with the RIM (raking, or iterative
    proportional fitting) algorithm, so that a sample matches known population
    targets. It is a Ruby port of the Python library weightipy.
  MSG
  spec.homepage      = 'https://github.com/pollandroll/counterweight'
  spec.license       = 'MIT'

  spec.required_ruby_version = '>= 3.4'

  spec.metadata = {
    'source_code_uri' => spec.homepage,
    'changelog_uri' => "#{spec.homepage}/blob/master/CHANGELOG.md",
    'bug_tracker_uri' => "#{spec.homepage}/issues",
    'rubygems_mfa_required' => 'true'
  }

  spec.files         = Dir['lib/**/*.rb', 'LICENSE', 'README.md', 'CHANGELOG.md']
  spec.require_paths = ['lib']
end
