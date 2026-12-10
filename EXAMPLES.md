# LocaleKit Examples

## Minimal English-Swedish setup

```ruby
# config/init/locale_kit.rb
LocaleKit.configure do |c|
  c.available_locales = %i[en sv]
  c.default_locale    = :en
end
```

```ruby
# app.rb
class App < Roda
  plugin :sessions, secret: ENV.fetch('SESSION_SECRET')
  plugin :route_csrf
  plugin :locale_kit

  route do |r|
    r.hash_branches

    r.root { I18n.t('greeting') }
  end
end
```

Visit `/`, get redirected to `/en` or `/sv` based on your browser language.

## With user preference resolver

```ruby
LocaleKit.configure do |c|
  c.available_locales = %i[en sv de fr]
  c.default_locale    = :en

  # Plug in however your app finds the current user from the Rack env.
  c.current_user_resolver do |env|
    user_id = env['rack.session'] && env['rack.session'][:user_id]
    user_id && User[user_id]
  end

  c.user_locale_resolver do |user|
    user.respond_to?(:preferred_locale) ? user.preferred_locale : nil
  end
end
```

Make sure your User model has a `preferred_locale` column. Update it from a settings page:

```ruby
r.post 'settings/locale' do
  current_user.update(preferred_locale: r.params['locale'])
  set_user_locale(r.params['locale'])
  r.redirect settings_path
end
```

## With MaxMind GeoLite2

```ruby
require 'maxmind/db'

GEO_DB = MaxMind::DB.new(
  File.expand_path('data/GeoLite2-Country.mmdb', __dir__),
  mode: MaxMind::DB::MODE_MEMORY
)

LocaleKit.configure do |c|
  c.available_locales = %i[en sv de fr es it]
  c.default_locale    = :en

  c.geo_resolver do |ip|
    record = GEO_DB.get(ip)
    record&.dig('country', 'iso_code')
  end
end
```

The block receives the request IP and returns a 2-letter country code (or nil). LocaleKit's built-in country-to-language map handles the rest.

## With ip-api.com (no local database)

```ruby
require 'net/http'
require 'json'

LocaleKit.configure do |c|
  c.available_locales = %i[en sv]
  c.default_locale    = :en

  c.geo_resolver do |ip|
    next nil if ip == '127.0.0.1' || ip.start_with?('192.168.', '10.')

    uri = URI("http://ip-api.com/json/#{ip}?fields=countryCode")
    response = Net::HTTP.get_response(uri)
    next nil unless response.is_a?(Net::HTTPSuccess)

    JSON.parse(response.body)['countryCode']
  rescue StandardError
    nil
  end
end
```

For production, cache the result. ip-api.com has rate limits and adds latency to every first-time visitor.

## Custom country to language mapping

The default map picks one primary language per country. Override for multilingual countries or custom needs:

```ruby
LocaleKit.configure do |c|
  c.available_locales = %i[en fr nl de]

  # Belgium has three official languages. Default to French.
  # Switzerland too. Default to German.
  c.country_language_map = LocaleKit::COUNTRY_LANGUAGES.merge(
    'BE' => :fr,
    'CH' => :de,
    'LU' => :fr
  )
end
```

## hreflang tags for SEO

```erb
<head>
  <% available_locales.each do |loc| %>
    <link rel="alternate" hreflang="<%= loc %>" href="<%= request.scheme %>://<%= request.host %><%= path_with_locale(loc) %>">
  <% end %>
  <link rel="alternate" hreflang="x-default" href="<%= request.scheme %>://<%= request.host %><%= path_with_locale(LocaleKit.configuration.default_locale) %>">
</head>
```

Tells search engines which URL serves which language for the same content.

## Login route setting locale

```ruby
r.post 'login' do
  user = User.authenticate(r.params['email'], r.params['password'])

  if user
    session[:user_id] = user.id

    if user.preferred_locale && LocaleKit.configuration.supports?(user.preferred_locale.to_sym)
      set_user_locale(user.preferred_locale)
    end

    r.redirect dashboard_path   # auto-localized via the path plugin override
  else
    flash[:error] = I18n.t('login.failed')
    r.redirect login_path
  end
end
```

## Excluding API paths

If your app serves both HTML and a JSON API, exclude the API:

```ruby
LocaleKit.configure do |c|
  c.available_locales = %i[en sv]
  c.excluded_paths = ['/assets', '/api', '/webhooks', '/health', '/favicon.ico']
end
```

API clients send `Accept: application/json` and would not benefit from a locale redirect anyway. The middleware also skips redirects for non-HTML requests as a safety net.

You can mix string prefixes and regular expressions:

```ruby
c.excluded_paths = ['/assets', %r{\.(?:json|xml)\z}]
```

## Custom switcher

The HTML in the README is just a starting point. Build it however fits your layout:

```erb
<div class="lang-picker">
  <% available_locales.each do |loc| %>
    <% if loc == current_locale %>
      <span class="active"><%= loc.to_s.upcase %></span>
    <% else %>
      <a href="<%= path_with_locale(loc) %>" rel="nofollow">
        <%= loc.to_s.upcase %>
      </a>
    <% end %>
  <% end %>
</div>
```

Note: this version uses GET links, which means the cookie does not get set. The user keeps the new locale only because the URL prefix takes precedence. To persist across pages without a URL prefix (e.g. after a form submission redirects somewhere else), use the POST form switcher from the README instead.

## Testing locale detection in isolation

```ruby
require 'locale_kit'
require 'rack/mock'

LocaleKit.configure do |c|
  c.available_locales = %i[en sv de]
  c.default_locale    = :en
end

env = Rack::MockRequest.env_for('/', 'HTTP_ACCEPT_LANGUAGE' => 'sv-SE,sv;q=0.9,en;q=0.8')
request = Rack::Request.new(env)

LocaleKit.detect(request)
# => :sv
```
