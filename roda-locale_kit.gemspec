# frozen_string_literal: true

require_relative 'lib/locale_kit/version'

Gem::Specification.new do |spec|
  spec.name        = 'roda-locale_kit'
  spec.version     = LocaleKit::VERSION
  spec.authors     = ['Marcel Asio']
  spec.email       = ['locale_kit@asio.se']
  spec.summary     = 'URL-prefix locale handling for Roda with detection cascade'
  spec.description = 'Roda plugin that handles /sv/ /en/ style locale URL prefixes ' \
                     'without polluting your routes. Detects locale via user preference, ' \
                     'cookie, Accept-Language, IP geolocation, and default fallback.'
  spec.license               = 'MIT'
  spec.required_ruby_version = '>= 3.4'

  spec.homepage = 'https://github.com/asio/roda-locale_kit'
  spec.metadata = {
    'homepage_uri'          => spec.homepage,
    'source_code_uri'       => spec.homepage,
    'changelog_uri'         => "#{spec.homepage}/blob/main/CHANGELOG.md",
    'rubygems_mfa_required' => 'true'
  }

  spec.files = Dir[
    'lib/**/*.rb',
    'README.md',
    'CHANGELOG.md',
    'EXAMPLES.md',
    'LICENSE'
  ]
  spec.require_paths = ['lib']

  spec.add_dependency 'i18n', '>= 1.8'
  spec.add_dependency 'logger', '>= 1.6'
  spec.add_dependency 'rack', '>= 2.2'
  spec.add_dependency 'roda', '>= 3.0'

  spec.add_development_dependency 'rack-test', '~> 2.1'
  spec.add_development_dependency 'rake',      '~> 13.0'
  spec.add_development_dependency 'rspec',     '~> 3.13'
  spec.add_development_dependency 'rubocop', '~> 1.69'
  spec.add_development_dependency 'rubocop-performance', '~> 1.23'
  spec.add_development_dependency 'rubocop-rake', '~> 0.6'
  spec.add_development_dependency 'rubocop-rspec', '~> 3.3'
end
