# frozen_string_literal: true

require 'spec_helper'

RSpec.describe LocaleKit do
  before do
    described_class.configure do |c|
      c.available_locales = %i[en sv]
      c.default_locale    = :en
    end
  end

  describe '.strip_locale_prefix' do
    it 'removes a supported locale prefix' do
      expect(described_class.strip_locale_prefix('/sv/users')).to eq('/users')
    end

    it 'leaves unsupported prefixes intact' do
      expect(described_class.strip_locale_prefix('/de/users')).to eq('/de/users')
    end

    it 'returns / when the path is exactly a locale prefix' do
      expect(described_class.strip_locale_prefix('/sv')).to eq('/')
    end

    it 'returns / for trailing-slashed locale-only paths' do
      expect(described_class.strip_locale_prefix('/sv/')).to eq('/')
    end

    it 'returns / for root path' do
      expect(described_class.strip_locale_prefix('/')).to eq('/')
    end

    it 'does not treat matching byte prefixes as locale prefixes' do
      expect(described_class.strip_locale_prefix('/svenska')).to eq('/svenska')
    end
  end

  describe '.excluded_path?' do
    before do
      described_class.configure do |c|
        c.excluded_paths = ['/assets', '/api', /\.json\z/]
      end
    end

    it 'matches string prefixes' do
      expect(described_class.excluded_path?('/assets/app.css')).to be true
      expect(described_class.excluded_path?('/assets')).to be true
    end

    it 'does not match unrelated prefixes' do
      expect(described_class.excluded_path?('/assetsfoo')).to be false
    end

    it 'matches regexp entries' do
      expect(described_class.excluded_path?('/users.json')).to be true
      expect(described_class.excluded_path?('/users')).to be false
    end
  end

  describe '.reset!' do
    it 'restores defaults' do
      described_class.configure { |c| c.default_locale = :sv }
      described_class.reset!
      expect(described_class.configuration.default_locale).to eq(:en)
    end
  end
end
