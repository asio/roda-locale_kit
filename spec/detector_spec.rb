# frozen_string_literal: true

require 'spec_helper'

RSpec.describe LocaleKit::Detector do
  let(:config) do
    LocaleKit::Configuration.new.tap do |c|
      c.available_locales = %i[en sv de]
      c.default_locale = :en
    end
  end

  def request_for(path, headers: {}, cookies: {})
    env = Rack::MockRequest.env_for(path)
    headers.each { |k, v| env["HTTP_#{k.upcase.tr('-', '_')}"] = v }
    cookies.each { |k, v| env['HTTP_COOKIE'] = "#{k}=#{v}" }
    Rack::Request.new(env)
  end

  def detect(request, chain: LocaleKit::Detector::DEFAULT_CHAIN, user: nil)
    described_class.new(config, chain: chain).detect(request, user: user)
  end

  describe 'mixed-case locales (:"pt-BR")' do
    before { config.available_locales = %i[en pt-BR] }

    it 'matches the exact-case Accept-Language tag' do
      request = request_for('/', headers: { 'accept-language' => 'pt-BR,en;q=0.5' })
      expect(detect(request)).to eq(:'pt-BR')
    end

    it 'matches a downcased Accept-Language tag to the canonical symbol' do
      request = request_for('/', headers: { 'accept-language' => 'pt-br' })
      expect(detect(request)).to eq(:'pt-BR')
    end

    it 'canonicalizes a wrong-case cookie value' do
      expect(detect(request_for('/', cookies: { 'locale' => 'pt-br' }))).to eq(:'pt-BR')
    end
  end

  describe 'cascade order' do
    it 'prefers user preference when resolvers configured' do
      config.user_locale_resolver { |u| u[:lang] }
      expect(detect(request_for('/'), user: { lang: 'sv' })).to eq(:sv)
    end

    it 'falls through to cookie when user has no preference' do
      expect(detect(request_for('/', cookies: { 'locale' => 'sv' }))).to eq(:sv)
    end

    it 'falls through to Accept-Language' do
      request = request_for('/', headers: { 'accept-language' => 'de,en;q=0.5' })
      expect(detect(request)).to eq(:de)
    end

    it 'falls through to IP geo when resolver configured' do
      config.geo_resolver { |_ip| 'SE' }
      expect(detect(request_for('/'))).to eq(:sv)
    end

    it 'falls back to default when everything else returns nil' do
      expect(detect(request_for('/'))).to eq(:en)
    end
  end

  describe 'cookie-name boundary' do
    it 'finds the cookie mid-header' do
      request = request_for('/', headers: { 'cookie' => 'session=abc123; locale=sv' })
      expect(detect(request, chain: [:cookie])).to eq(:sv)
    end

    it 'ignores a cookie whose name merely contains the configured name' do
      request = request_for('/', headers: { 'cookie' => 'user_locale=sv' })
      expect(detect(request, chain: [:cookie])).to eq(:en)
    end
  end

  describe 'custom chain entries' do
    it 'accepts callables receiving (request, user, config)' do
      subdomain = lambda do |request, _user, cfg|
        sub = request.host.split('.').first.to_sym
        sub if cfg.supports?(sub)
      end

      request = request_for('http://sv.example.com/')
      expect(detect(request, chain: [subdomain])).to eq(:sv)
    end

    it 'falls through a callable returning nil to later steps' do
      request = request_for('/', cookies: { 'locale' => 'de' })
      chain = [->(_r, _u, _c) {}, :cookie]
      expect(detect(request, chain: chain)).to eq(:de)
    end
  end

  describe 'accept_language step' do
    def accept(header)
      detect(request_for('/', headers: { 'accept-language' => header }), chain: [:accept_language])
    end

    it 'picks the highest-weighted supported tag' do
      expect(accept('fr;q=0.9,sv;q=0.8,en;q=0.1')).to eq(:sv)
    end

    it 'falls back to base language when full tag is unsupported' do
      expect(accept('sv-SE')).to eq(:sv)
    end

    it 'parses tags with whitespace around the q parameter (RFC 9110 OWS)' do
      expect(accept('fr; q=0.9, sv; q=0.8')).to eq(:sv)
    end

    it 'skips tags with q=0 (not acceptable)' do
      expect(accept('sv;q=0,en;q=0.5')).to eq(:en)
    end

    it 'falls back to default when header is missing' do
      expect(detect(request_for('/'), chain: [:accept_language])).to eq(:en)
    end
  end

  describe 'ip_geolocation step' do
    def geo_detect
      detect(request_for('/'), chain: [:ip_geolocation])
    end

    it 'falls back to default without a configured resolver' do
      expect(geo_detect).to eq(:en)
    end

    it 'maps known country code to supported locale' do
      config.geo_resolver { |_ip| 'SE' }
      expect(geo_detect).to eq(:sv)
    end

    it 'falls back to default when country maps to unsupported locale' do
      config.geo_resolver { |_ip| 'JP' }
      expect(geo_detect).to eq(:en)
    end

    it 'swallows resolver exceptions and falls back to default' do
      config.logger = Logger.new(IO::NULL)
      config.geo_resolver { |_ip| raise 'boom' }
      expect(geo_detect).to eq(:en)
    end

    it 'logs resolver exceptions through config.logger at warn level' do
      sink = StringIO.new
      config.logger = Logger.new(sink)
      config.geo_resolver { |_ip| raise 'boom' }
      geo_detect
      expect(sink.string).to match(/WARN.*locale_kit.*geo_resolver raised.*boom/)
    end
  end
end
