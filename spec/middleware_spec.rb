# frozen_string_literal: true

require 'spec_helper'

RSpec.describe LocaleKit::Middleware do
  let(:downstream) do
    lambda do |env|
      [200, { 'Content-Type' => 'text/plain' },
       ["path=#{env['PATH_INFO']};locale=#{env['locale_kit.locale']}"]]
    end
  end

  let(:app) { described_class.new(downstream) }

  before do
    LocaleKit.configure do |c|
      c.available_locales = %i[en sv]
      c.default_locale    = :en
    end
  end

  def call(path, headers = {})
    env = Rack::MockRequest.env_for(path)
    headers.each { |k, v| env["HTTP_#{k.upcase.tr('-', '_')}"] = v }
    app.call(env)
  end

  context 'when path carries a supported locale prefix' do
    it 'strips the prefix from PATH_INFO' do
      status, _h, body = call('/sv/users', 'accept' => 'text/html')
      expect(status).to eq(200)
      expect(body.first).to eq('path=/users;locale=sv')
    end

    it 'reduces locale-only path to /' do
      _s, _h, body = call('/sv', 'accept' => 'text/html')
      expect(body.first).to eq('path=/;locale=sv')
    end
  end

  context 'when path has no locale prefix' do
    it 'redirects HTML GET to default-localized URL' do
      status, headers, _b = call('/users', 'accept' => 'text/html')
      expect(status).to eq(302)
      expect(headers['location']).to eq('/en/users')
    end

    it 'marks the redirect uncacheable, its target varies per user' do
      _s, headers, _b = call('/users', 'accept' => 'text/html')
      expect(headers['cache-control']).to eq('no-store')
      expect(headers['vary']).to eq('Accept-Language, Cookie')
    end

    it 'preserves query string on redirect' do
      env = Rack::MockRequest.env_for('/users?page=2')
      env['HTTP_ACCEPT'] = 'text/html'
      status, headers, _b = app.call(env)
      expect(status).to eq(302)
      expect(headers['location']).to eq('/en/users?page=2')
    end

    it 'does not redirect for non-HTML accept headers' do
      status, _h, body = call('/users.json', 'accept' => 'application/json')
      expect(status).to eq(200)
      expect(body.first).to eq('path=/users.json;locale=en')
    end
  end

  context 'when path is excluded' do
    it 'passes through without redirect, prefix stripping or detection' do
      calls = 0
      LocaleKit.configure { |c| c.current_user_resolver { |_env| calls += 1 } }

      status, _h, body = call('/assets/app.css', 'accept' => 'text/css')

      expect(status).to eq(200)
      expect(body.first).to eq('path=/assets/app.css;locale=')
      expect(calls).to eq(0)
    end

    it 'runs detection when detect_on_excluded_paths is true' do
      LocaleKit.configure { |c| c.detect_on_excluded_paths = true }

      status, _h, body = call('/assets/app.css', 'accept' => 'text/css')

      expect(status).to eq(200)
      expect(body.first).to eq('path=/assets/app.css;locale=en')
    end
  end

  context 'with resolver timing' do
    it 'does not resolve the current user when path has a locale prefix' do
      calls = 0
      LocaleKit.configure do |c|
        c.current_user_resolver { |_env| calls += 1 }
      end

      status, _h, body = call('/sv/users', 'accept' => 'text/html')

      expect(status).to eq(200)
      expect(body.first).to eq('path=/users;locale=sv')
      expect(calls).to eq(0)
    end

    it 'still resolves the current user when detection is needed' do
      calls = 0
      LocaleKit.configure do |c|
        c.current_user_resolver { |_env| calls += 1 }
      end

      status, headers, _body = call('/users', 'accept' => 'text/html')

      expect(status).to eq(302)
      expect(headers['location']).to eq('/en/users')
      expect(calls).to eq(1)
    end
  end

  context 'when current_user_resolver raises' do
    before do
      LocaleKit.configure do |c|
        c.current_user_resolver { |_env| raise 'session store down' }
        c.user_locale_resolver  { |user| user&.locale }
      end
    end

    it 'treats the user as anonymous and continues the cascade' do
      status, headers, _b = call('/users', 'accept'          => 'text/html',
                                           'accept-language' => 'sv')
      expect(status).to eq(302)
      expect(headers['location']).to eq('/sv/users')
    end

    it 'logs the resolver error at warn level' do
      logger = instance_double(Logger, warn: nil)
      LocaleKit.configure { |c| c.logger = logger }

      call('/users', 'accept' => 'text/html')

      expect(logger).to have_received(:warn)
        .with(/current_user_resolver raised RuntimeError: session store down/)
    end
  end

  context 'with I18n.locale restoration' do
    it 'restores the previous thread locale when the response body closes' do
      I18n.locale = :en
      _s, _h, body = call('/sv/users', 'accept' => 'text/html')

      expect(I18n.locale).to eq(:sv)
      body.close
      expect(I18n.locale).to eq(:en)
    end

    it 'restores the previous thread locale when the downstream app raises' do
      I18n.locale = :en
      raising = described_class.new(->(_env) { raise 'boom' })
      env = Rack::MockRequest.env_for('/sv/users')

      expect { raising.call(env) }.to raise_error('boom')
      expect(I18n.locale).to eq(:en)
    end
  end

  context 'when app is mounted under a SCRIPT_NAME' do
    it 'includes SCRIPT_NAME in the redirect Location' do
      env = Rack::MockRequest.env_for('/users')
      env['SCRIPT_NAME'] = '/app'
      env['HTTP_ACCEPT'] = 'text/html'
      status, headers, _b = app.call(env)
      expect(status).to eq(302)
      expect(headers['location']).to eq('/app/en/users')
    end
  end
end
