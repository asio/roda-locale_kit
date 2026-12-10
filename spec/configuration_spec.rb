# frozen_string_literal: true

require 'spec_helper'

RSpec.describe LocaleKit::Configuration do
  subject(:config) { described_class.new }

  describe 'defaults' do
    it 'available_locales = [:en]' do
      expect(config.available_locales).to eq([:en])
    end

    it 'default_locale = :en' do
      expect(config.default_locale).to eq(:en)
    end

    it 'cookie_name = "locale"' do
      expect(config.cookie_name).to eq('locale')
    end

    it 'cookie_max_age = one year' do
      expect(config.cookie_max_age).to eq(365 * 24 * 60 * 60)
    end

    it 'excluded_paths includes assets, api, favicon, robots, sitemap' do
      expect(config.excluded_paths).to include('/assets', '/api',
                                               '/favicon.ico', '/robots.txt', '/sitemap.xml')
    end

    it 'detect_on_excluded_paths = false' do
      expect(config.detect_on_excluded_paths).to be false
    end

    it 'country_language_map is the bundled mapping' do
      expect(config.country_language_map).to eq(LocaleKit::COUNTRY_LANGUAGES)
    end

    it 'logger is a Logger writing to $stdout' do
      expect(config.logger).to be_a(Logger)
    end
  end

  describe 'logger=' do
    it 'accepts an injected logger' do
      custom = Logger.new(StringIO.new)
      config.logger = custom
      expect(config.logger).to be(custom)
    end
  end

  describe 'setters' do
    it 'available_locales= coerces to symbols and precomputes path prefixes' do
      config.available_locales = %w[en sv de]

      expect(config.available_locales).to eq(%i[en sv de])
      expect(config.locale_path_prefixes).to eq([
                                                  ['/en', '/en/', :en],
                                                  ['/sv', '/sv/', :sv],
                                                  ['/de', '/de/', :de]
                                                ])
    end

    it 'default_locale= adds the locale to I18n.available_locales' do
      config.default_locale = :fi
      expect(I18n.available_locales).to include(:fi)
    end

    it 'default_locale= coerces to symbol' do
      config.default_locale = 'sv'
      expect(config.default_locale).to eq(:sv)
    end

    it 'cookie_name= accepts a string' do
      config.cookie_name = '_my_app.locale'
      expect(config.cookie_name).to eq('_my_app.locale')
    end

    it 'block resolvers are stored' do
      config.user_locale_resolver(&:lang)
      config.current_user_resolver { |env| env['rack.session'][:user_id] }
      config.geo_resolver { |_ip| 'SE' }
      expect(config.user_locale_resolver).to be_a(Proc)
      expect(config.current_user_resolver).to be_a(Proc)
      expect(config.geo_resolver).to be_a(Proc)
    end
  end

  describe '#excluded_paths=' do
    it 'precompiles string prefixes and regexp entries used by runtime matching' do
      config.excluded_paths = ['/assets/', '/api', /\.json\z/]

      expect(config.excluded_paths).to eq(['/assets/', '/api', /\.json\z/])
      expect(config.excluded_path_prefixes).to eq(['/assets', '/api'])
      expect(config.excluded_path_prefix_slashes).to eq(['/assets/', '/api/'])
      expect(config.excluded_path_regexps).to eq([/\.json\z/])
    end
  end

  describe '#supports?' do
    before { config.available_locales = %i[en sv] }

    it 'true for configured locales' do
      expect(config.supports?(:en)).to be true
      expect(config.supports?('sv')).to be true
    end

    it 'false for unconfigured locales' do
      expect(config.supports?(:de)).to be false
    end

    it 'false for nil' do
      expect(config.supports?(nil)).to be false
    end

    it 'false for non-string, non-symbol values' do
      expect(config.supports?(['en'])).to be false
    end
  end

  describe '#canonical' do
    let(:config) do
      described_class.new.tap { |c| c.available_locales = %i[en pt-BR] }
    end

    it 'returns the configured symbol for symbol, string and downcased input' do
      expect(config.canonical(:'pt-BR')).to eq(:'pt-BR')
      expect(config.canonical('pt-BR')).to eq(:'pt-BR')
      expect(config.canonical('pt-br')).to eq(:'pt-BR')
      expect(config.canonical(:'pt-br')).to eq(:'pt-BR')
    end

    it 'returns nil for unsupported values and nil' do
      expect(config.canonical('de')).to be_nil
      expect(config.canonical(nil)).to be_nil
    end
  end
end
