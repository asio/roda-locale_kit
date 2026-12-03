# frozen_string_literal: true

require 'rspec'
require 'rack/test'
require 'roda'
require_relative '../lib/locale_kit'
require_relative '../lib/roda/plugins/locale_kit'

RSpec.configure do |config|
  config.include Rack::Test::Methods

  config.expect_with :rspec do |expectations|
    expectations.include_chain_clauses_in_custom_matcher_descriptions = true
  end

  config.mock_with :rspec do |mocks|
    mocks.verify_partial_doubles = true
  end

  config.shared_context_metadata_behavior = :apply_to_host_groups
  config.disable_monkey_patching!
  config.warnings = false
  config.order = :random

  config.before do
    LocaleKit.reset!
  end
end
