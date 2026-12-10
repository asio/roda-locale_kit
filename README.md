# LocaleKit

A Roda plugin (and Rack middleware) for URL-prefix locale handling with a detection cascade.

LocaleKit lets you serve a multilingual site under `/sv/`, `/en/`, `/de/` style URLs without putting the locale in any of your route definitions. The middleware strips the prefix before Roda's router runs, and the `path` helpers add it back when generating links.

- [Features](#features)
- [Installation](#installation)
- [Configuration](#configuration)
- [Configuration reference](#configuration-reference)
- [How requests flow](#how-requests-flow)
- [Detection order](#detection-order)
- [Routes stay clean](#routes-stay-clean)
- [Generating links](#generating-links)
- [What the middleware sets](#what-the-middleware-sets)
- [Switching language](#switching-language)
- [Login flow](#login-flow)
- [Excluded paths](#excluded-paths)
- [Custom detection chain](#custom-detection-chain)
- [Standalone Rack apps](#standalone-rack-apps)
- [What LocaleKit does not do](#what-locale-kit-does-not-do)
- [More examples](#more-examples)
- [License](#license)

## Features

- URL prefix routing: `/sv/about`, `/en/about`. Routes stay locale-agnostic.
- Detection cascade: user preference, cookie, Accept-Language header, IP geolocation, default.
- Pluggable user resolver and geo resolver. No hard dependency on a specific auth library or geo backend.
- Wraps Roda's `:path` plugin so generated helpers auto-localize: `*_path`, the named `*_url` helpers (from `url:` / `url_only:`), the object forms `path(@obj)` / `url(@obj)`, and `link_to` String hrefs.
- Mounts a `POST /locale/:locale` switcher route via `hash_branches`.
- Country-to-language map covering EU and major markets, replaceable in config.
- Works behind reverse proxies and mounted apps — redirects respect `SCRIPT_NAME`.
- The middleware can be used standalone on any Rack app; the path-helper auto-localization is the Roda-specific bit.

## Installation

```ruby
# Gemfile
gem 'roda-locale_kit'
```

The gem name carries the `roda-` prefix; the library, require path, and plugin keep the `locale_kit` name.

```ruby
class App < Roda
  plugin :sessions, secret: ENV.fetch('SESSION_SECRET')
  plugin :route_csrf
  plugin :locale_kit
end
```

`:sessions` and `:route_csrf` must be loaded first: the plugin refuses to load without `check_csrf!`, since an unprotected switcher POST is forgeable by any cross-site form. If other middleware handles CSRF, opt out with `plugin :locale_kit, require_csrf: false`.

The plugin pulls in `:path`, `:hash_branches`, `:cookies`, and `:link_to` as dependencies. Loading the plugin twice on the same app is a no-op the second time.

## Configuration

```ruby
# config/init/locale_kit.rb (or wherever your initializers live)
LocaleKit.configure do |c|
  c.available_locales = %i[en sv de]
  c.default_locale    = :en
  c.cookie_name       = '_my_app.locale'

  # Resolve the current user from the Rack env. No default — plug in
  # your auth scheme. Return any object (or nil); it is forwarded to
  # user_locale_resolver below.
  c.current_user_resolver do |env|
    user_id = env['rack.session'] && env['rack.session'][:user_id]
    user_id && User[user_id]
  end

  # Resolve locale from the object returned by current_user_resolver.
  # Return a symbol or string locale, or nil.
  c.user_locale_resolver do |user|
    user.preferred_locale if user.respond_to?(:preferred_locale)
  end

  # Resolve country code from an IP. Return a 2-letter ISO code or nil.
  # No default backend. Plug in MaxMind, ip-api, or any other service.
  c.geo_resolver do |ip|
    record = MAXMIND_DB.get(ip)
    record&.dig('country', 'iso_code')
  end
end
```

`LocaleKit.configure` can be called more than once; later blocks add to or override the same configuration object. Treat it as boot-time setup — don't change values per request.

## Configuration reference

| Attribute | Type | Default | Notes |
| --- | --- | --- | --- |
| `available_locales` | Array of Symbols | `[:en]` | Setter coerces strings to symbols and adds them to `I18n.available_locales` (union), so `I18n.locale =` never raises for a locale LocaleKit supports. |
| `default_locale` | Symbol | `:en` | Final fallback in the cascade. |
| `cookie_name` | String | `'locale'` | Set the cookie name to something app-specific in production. |
| `cookie_max_age` | Integer (seconds) | 1 year | Used when `set_user_locale` writes the cookie. |
| `excluded_paths` | Array of String / Regexp | see below | Bypass locale handling entirely. String entries are prefix matches; Regexp entries are matched against the full path. |
| `detect_on_excluded_paths` | Boolean | `true` | Run the detection cascade on excluded paths so `I18n.locale` is set there too. Set to `false` to skip detection (and the resolver calls it makes) on static/API paths. |
| `country_language_map` | Hash | `LocaleKit::COUNTRY_LANGUAGES` | ISO-3166-1 alpha-2 → language symbol. Used by the geo step. |
| `current_user_resolver` | Proc (block) | `nil` | Receives Rack `env`, returns any object (or `nil`). Errors are swallowed (anonymous). |
| `user_locale_resolver` | Proc (block) | `nil` | Receives the object from `current_user_resolver`, returns a locale or `nil`. Errors are swallowed. |
| `geo_resolver` | Proc (block) | `nil` | Receives the request IP, returns an ISO country code (string) or `nil`. Errors are swallowed. |

Default `excluded_paths`: `/assets`, `/api`, `/favicon.ico`, `/robots.txt`, `/sitemap.xml`.

## How requests flow

1. Browser requests `/about`.
2. Middleware sees no locale prefix. Runs the detection cascade.
3. Detected locale is `:sv`. Middleware redirects (302) to `/sv/about`.
4. Browser requests `/sv/about`.
5. Middleware extracts `:sv`, sets `I18n.locale = :sv` and `env['locale_kit.locale'] = :sv`, rewrites `PATH_INFO` to `/about`.
6. Roda's router matches `r.is 'about'` as if no prefix existed.
7. View renders. The `path` helpers prepend `/sv/` to all generated links.

Non-HTML requests (JSON, etc.) are not redirected — the middleware sets the locale in place and passes the request through with `PATH_INFO` intact.

The 302 carries `Cache-Control: no-store` and `Vary: Accept-Language, Cookie`: its target depends on the visitor, so a CDN configured to cache redirects must never pin one user's locale for everyone.

## Detection order

1. **User preference**. If a user is logged in and the resolver returns a supported locale, use it.
2. **Cookie**. If the user has explicitly chosen a language before, use the saved cookie value.
3. **Accept-Language header**. Pick the highest-ranked supported language. Tries exact match first (`en-US`), then base language (`en`).
4. **IP geolocation**. If a geo resolver is configured, look up the country and map to a primary language via `country_language_map`.
5. **Default**. The locale set in `default_locale`.

A resolver block that raises is treated as "no result" — the error is logged at warn and the cascade moves on. This applies to all three user-code hooks: `current_user_resolver` (the user counts as anonymous), `user_locale_resolver`, and `geo_resolver`. Cookie and Accept-Language don't run user code, so they don't need the safety net.

## Routes stay clean

```ruby
class App < Roda
  plugin :locale_kit

  path :about, '/about-us'
  path User do |u|
    "/users/#{u.id}"
  end

  route do |r|
    r.hash_branches            # mounts /locale/:loc for the switcher

    r.root { 'Hello' }
    r.is 'about-us' do
      view('about')
    end
    r.is 'users', Integer do |id|
      user = User[id]
      "Profile for #{user.name}, link: #{path(user)}"
    end
  end
end
```

No `/sv/` or `/en/` in any of these. The middleware strips the prefix on the way in, and the helpers prepend it on the way out.

## Generating links

```erb
<%= about_path %>              <%# /sv/about-us  when current locale is :sv %>
<%= path(@user) %>             <%# /sv/users/42  via object dispatch %>
<%= localized_url('/cart') %>  <%# /sv/cart      explicit helper for arbitrary paths %>
```

`localized_url` strips any existing locale prefix before adding a new one, so passing an already-localized path is safe:

```ruby
localized_url('/en/cart', locale: :sv)  # => "/sv/cart"
```

The following pass through unchanged (no prefix added):

- URLs with any URI scheme (`http://`, `https://`, `mailto:`, `tel:`, `sms:`, …) and protocol-relative `//host` URLs.
- Paths matching `excluded_paths`.

For explicit cross-locale links (e.g. hreflang tags or a custom switcher):

```erb
<link rel="alternate" hreflang="sv" href="<%= path_with_locale(:sv) %>">
<link rel="alternate" hreflang="en" href="<%= path_with_locale(:en) %>">
```

## What the middleware sets

On every non-excluded request, the middleware sets two pieces of state:

- `request.env['locale_kit.locale']` — Symbol. Read this from any downstream middleware or framework that needs the active locale.
- `I18n.locale` — same value, always set; `i18n` is a hard runtime dependency and the configured locales are added to `I18n.available_locales` automatically.

`PATH_INFO` is rewritten to remove the locale prefix before your routes see it.

`I18n.locale` is thread-local and app-server threads are pooled, so the middleware restores the previous value once the response body closes — no later request on the thread inherits this one's locale.

For requests that match `excluded_paths`, the locale is still detected and applied to `env['locale_kit.locale']` and `I18n.locale`, but `PATH_INFO` is left untouched and no redirect is issued. If nothing on those paths is locale-dependent, set `detect_on_excluded_paths = false` to skip detection there entirely — this avoids calling `current_user_resolver` (and potentially `geo_resolver`) on every asset request, and leaves `env['locale_kit.locale']` unset on those paths.

## Switching language

The plugin mounts a `POST /locale/:locale` switcher via `hash_branches`. Drop this snippet into your layout — page structure varies per project, so we ship the HTML for you to adapt rather than a bundled partial:

```erb
<nav class="locale-switcher" aria-label="Language">
  <ul>
    <% available_locales.each do |loc| %>
      <li>
        <% if loc == current_locale %>
          <strong><%= loc.to_s.upcase %></strong>
        <% else %>
          <form action="/locale/<%= loc %>" method="post" style="display:inline">
            <%= csrf_tag if respond_to?(:csrf_tag) %>
            <input type="hidden" name="return_to" value="<%= request.path_info %>">
            <button type="submit"><%= loc.to_s.upcase %></button>
          </form>
        <% end %>
      </li>
    <% end %>
  </ul>
</nav>
```

The switcher route calls `check_csrf!`, so the `csrf_tag` in the form is required (loading `:route_csrf` is enforced at plugin load, see Installation).

The route sets the cookie, then redirects to the same path under the new locale prefix. Posting to an unsupported locale returns a 404. `return_to` must be an app-relative path starting with `/`; absolute URLs or malformed values fall back to `/`, so the redirect can never leave your origin.

A GET-link version (see [EXAMPLES.md](EXAMPLES.md)) is simpler but does *not* set the cookie — the user keeps the new locale only as long as the URL prefix carries it.

## Login flow

When a user logs in, set their preferred locale immediately:

```ruby
r.post 'login' do
  user = User.authenticate(r.params['email'], r.params['password'])
  if user
    session[:user_id] = user.id
    set_user_locale(user.preferred_locale) if user.preferred_locale
    r.redirect dashboard_path
  end
end
```

`set_user_locale` silently ignores unsupported values, so you can pass `user.preferred_locale` directly without an extra `supports?` check. It does *not* update `request.env['locale_kit.locale']` for the current request — that's already been decided by the time you hit the action.

## Excluded paths

By default these paths skip locale handling: `/assets`, `/api`, `/favicon.ico`, `/robots.txt`, `/sitemap.xml`. Override:

```ruby
LocaleKit.configure do |c|
  c.excluded_paths = ['/assets', '/api', '/webhooks', '/health', %r{\.json\z}]
end
```

String entries are treated as path prefixes (trailing slash optional). Regexp entries are matched against the full path. API endpoints typically should not redirect, so list them here.

`localized_url` and the auto-localized `path` helpers leave excluded paths unchanged when generating links.

## Custom detection chain

The default cascade is exposed as `LocaleKit::Detector::DEFAULT_CHAIN` — an array of Symbols naming the built-in steps: `:user_preference`, `:cookie`, `:accept_language`, `:ip_geolocation`. Swap, reorder, or extend it by instantiating `Detector` with a custom `chain:`:

```ruby
subdomain = lambda do |request, _user, config|
  candidate = request.host.split('.').first.to_sym
  candidate if config.supports?(candidate)
end

chain = [subdomain, *LocaleKit::Detector::DEFAULT_CHAIN]
detector = LocaleKit::Detector.new(LocaleKit.configuration, chain: chain)
detector.detect(Rack::Request.new(env))
```

A custom step is anything responding to `call(request, user, config)`, returning a Symbol from `available_locales` or `nil` to fall through. The final `default_locale` fallback is built into `Detector#detect`, so it never needs a chain entry.

To replace the middleware's cascade globally, you currently need to wrap it — there is no per-process detection-chain hook on the middleware itself. PRs welcome.

## Standalone Rack apps

LocaleKit's middleware and helpers work without Roda. The auto-localized `path` helpers are Roda-specific, but everything else is just Rack:

```ruby
require 'locale_kit'

LocaleKit.configure do |c|
  c.available_locales = %i[en sv]
  c.default_locale    = :en
end

class MyApp
  include LocaleKit::Helpers   # needs `request` and `response` in scope

  def call(env)
    # ...
  end
end

use LocaleKit::Middleware
run MyApp.new
```

For frameworks that don't expose `request`/`response` the same way Roda does, call `LocaleKit.detect(Rack::Request.new(env))` directly and read `env['locale_kit.locale']` yourself.

## What LocaleKit does not do

- It does not translate strings. Use the `i18n` gem (or [roda-i18n](https://github.com/kematzy/roda-i18n)) for that.
- It does not store the user's preferred locale in the database. Your app does.
- It does not ship a geo backend. Plug in MaxMind GeoLite2, ip-api.com, or similar via `geo_resolver`.
- It does not handle subdomain or domain-based locales (`sv.example.com`, `example.se`). URL prefix only — although you can write a custom chain step for it (see [Custom detection chain](#custom-detection-chain)).

## More examples

See [EXAMPLES.md](EXAMPLES.md) for: MaxMind setup, ip-api.com integration, hreflang tags, custom country mappings, testing locale detection in isolation, and a few other recipes.

For the full API, see the generated RDoc — start at `LocaleKit`, `LocaleKit::Configuration`, and `Roda::RodaPlugins::LocaleKit`.

## License

MIT.
