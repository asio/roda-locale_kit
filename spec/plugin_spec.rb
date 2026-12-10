# frozen_string_literal: true

require 'spec_helper'
require 'rack/builder'

RSpec.describe 'Roda :locale_kit plugin' do
  let(:app) do
    Class.new(Roda) do
      plugin :locale_kit, require_csrf: false
      path :users, '/users'
      path(:user) { |id| "/users/#{id}" }
      path :doc,  '/docs',  url: true
      path :feed, '/feed',  url_only: true
      path :legal, '/legal', url: :legal_link

      route do |r|
        r.hash_branches

        r.on 'users' do
          r.is do
            "users #{r.env['locale_kit.locale']} link=#{users_path}"
          end
          r.is Integer do |id|
            "user/#{id} #{r.env['locale_kit.locale']} link=#{user_path(id)}"
          end
        end

        r.is 'urls' do
          "path=#{doc_path} url=#{doc_url} feed=#{feed_url} legal=#{legal_link}"
        end

        r.is 'links' do
          [link_to('Privacy', '/legal/privacy'),
           link_to('Users', :users),
           link_to('Ext', 'https://example.com')].join(' | ')
        end

        r.is do
          "root #{r.env['locale_kit.locale']}"
        end
      end
    end
  end

  before do
    LocaleKit.configure do |c|
      c.available_locales = %i[en sv]
      c.default_locale    = :en
    end
  end

  describe 'CSRF requirement' do
    it 'refuses to load without :route_csrf' do
      expect do
        Class.new(Roda) { plugin :locale_kit }
      end.to raise_error(LocaleKit::ConfigurationError, /route_csrf/)
    end

    it 'loads when :route_csrf is present' do
      expect do
        Class.new(Roda) do
          plugin :sessions, secret: 'a' * 64
          plugin :route_csrf
          plugin :locale_kit
        end
      end.not_to raise_error
    end

    it 'loads with require_csrf: false when the host vouches for its own CSRF' do
      expect do
        Class.new(Roda) { plugin :locale_kit, require_csrf: false }
      end.not_to raise_error
    end

    context 'with :route_csrf loaded' do
      let(:app) do
        Class.new(Roda) do
          plugin :sessions, secret: 'a' * 64
          plugin :route_csrf
          plugin :locale_kit

          route do |r|
            r.hash_branches
            r.root { csrf_tag('/locale/en') }
          end
        end
      end

      it 'rejects a switcher POST without a token' do
        get '/sv'
        expect { post '/locale/en', return_to: '/' }
          .to raise_error(Roda::RodaPlugins::RouteCsrf::InvalidToken)
      end

      it 'accepts a switcher POST with a valid token' do
        get '/sv'
        token = last_response.body[/value="([^"]+)"/, 1]

        post '/locale/en', _csrf: token, return_to: '/users'
        expect(last_response.status).to eq(302)
        expect(last_response.headers['Location']).to eq('/en/users')
      end
    end
  end

  describe 'middleware integration' do
    it 'strips /sv/ prefix and exposes locale to handlers' do
      get '/sv/users'
      expect(last_response.status).to eq(200)
      expect(last_response.body).to start_with('users sv')
    end

    it 'redirects unprefixed HTML GET to default locale' do
      get '/', {}, 'HTTP_ACCEPT' => 'text/html'
      expect(last_response.status).to eq(302)
      expect(last_response.headers['Location']).to eq('/en')
    end
  end

  describe '#path override' do
    it 'auto-localizes named paths' do
      get '/sv/users'
      expect(last_response.body).to eq('users sv link=/sv/users')
    end

    it 'auto-localizes paths with arguments' do
      get '/sv/users/42'
      expect(last_response.body).to eq('user/42 sv link=/sv/users/42')
    end

    it 'does not double-prefix already-localized paths' do
      get '/en/users'
      expect(last_response.body).to eq('users en link=/en/users')
    end
  end

  describe 'named *_url helpers' do
    it 'localizes the url sibling of a url: true pair, not just the path' do
      get '/sv/urls'
      expect(last_response.body).to include('path=/sv/docs')
      expect(last_response.body).to include('url=http://example.org/sv/docs')
    end

    it 'localizes a url_only: true helper' do
      get '/sv/urls'
      expect(last_response.body).to include('feed=http://example.org/sv/feed')
    end

    it 'localizes a custom-named url helper (url: :legal_link)' do
      get '/sv/urls'
      expect(last_response.body).to include('legal=http://example.org/sv/legal')
    end
  end

  describe '#link_to override' do
    it 'locale-prefixes a String href' do
      get '/sv/links'
      expect(last_response.body).to include('<a href="/sv/legal/privacy">Privacy</a>')
    end

    it 'locale-prefixes a Symbol (named-route) href via the path plugin' do
      get '/sv/links'
      expect(last_response.body).to include('<a href="/sv/users">Users</a>')
    end

    it 'leaves absolute URLs untouched' do
      get '/sv/links'
      expect(last_response.body).to include('<a href="https://example.com">Ext</a>')
    end
  end

  describe 'POST /locale/:locale switcher' do
    it 'sets the cookie with the documented attributes' do
      post '/locale/sv', return_to: '/'
      cookie = last_response.headers['Set-Cookie']

      expect(cookie).to match(/max-age=31536000/i)
      expect(cookie).to match(/samesite=lax/i)
      expect(cookie).to include('path=/')
      expect(cookie).not_to match(/httponly/i) # client-side switchers read it
    end

    it 'sets the cookie and redirects to localized return_to' do
      post '/locale/sv', return_to: '/users'
      expect(last_response.status).to eq(302)
      expect(last_response.headers['Location']).to eq('/sv/users')
      expect(last_response.headers['Set-Cookie']).to match(/\Alocale=sv;/)
    end

    it 'redirects to /:locale when return_to is /' do
      post '/locale/sv', return_to: '/'
      expect(last_response.headers['Location']).to eq('/sv')
    end

    it 'defaults return_to to / when omitted' do
      post '/locale/en'
      expect(last_response.headers['Location']).to eq('/en')
    end

    it '404s for unsupported locale' do
      post '/locale/de', return_to: '/'
      expect(last_response.status).to eq(404)
    end

    it 'strips an existing locale prefix from return_to before localizing' do
      post '/locale/sv', return_to: '/en/users'
      expect(last_response.headers['Location']).to eq('/sv/users')
    end

    it 'falls back to / when return_to is not a String' do
      post '/locale/sv', 'return_to[]' => '/users'
      expect(last_response.status).to eq(302)
      expect(last_response.headers['Location']).to eq('/sv')
    end

    it 'falls back to / when return_to is not an app-relative path' do
      post '/locale/sv', return_to: 'https://evil.example/phish'
      expect(last_response.status).to eq(302)
      expect(last_response.headers['Location']).to eq('/sv')
    end
  end

  describe 'mounted app with add_script_name' do
    let(:roda_app) do
      Class.new(Roda) do
        opts[:add_script_name] = true
        plugin :locale_kit, require_csrf: false
        path :users, '/users'
        path :doc, '/docs', url: true

        route do |r|
          r.hash_branches
          r.is('users') { "link=#{users_path}" }
          r.is('urls')  { "path=#{doc_path} url=#{doc_url}" }
        end
      end
    end

    let(:app) do
      inner = roda_app
      Rack::Builder.new { map('/app') { run inner } }.to_app
    end

    it 'keeps SCRIPT_NAME in front of the locale in generated paths' do
      get '/app/sv/users'
      expect(last_response.body).to eq('link=/app/sv/users')
    end

    it 'keeps SCRIPT_NAME in front of the locale in url helpers' do
      get '/app/sv/urls'
      expect(last_response.body)
        .to eq('path=/app/sv/docs url=http://example.org/app/sv/docs')
    end

    it 'generates the same shape the middleware redirect produces' do
      get '/app/users', {}, 'HTTP_ACCEPT' => 'text/html'
      expect(last_response.status).to eq(302)
      expect(last_response.headers['Location']).to eq('/app/en/users')
    end
  end

  describe 'middleware idempotency' do
    it 'does not re-register middleware when plugin is loaded again' do
      mw_before = app.instance_variable_get(:@middleware).dup
      app.plugin :locale_kit
      mw_after = app.instance_variable_get(:@middleware)
      expect(mw_after.size).to eq(mw_before.size)
    end
  end
end
