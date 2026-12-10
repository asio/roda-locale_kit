# Changelog

All notable changes to roda-locale_kit. Format roughly follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); this project uses
SemVer per [SemVer 2.0](https://semver.org/spec/v2.0.0.html).

## [2.0.0] - 2026-12-10

Breaking upgrade notes: the plugin now raises at load unless Roda's
`:route_csrf` plugin is loaded first (opt out with
`plugin :locale_kit, require_csrf: false`); named `*_url` helpers now
carry the locale prefix, changing absolute URLs the app emits; and
`detect_on_excluded_paths` defaults to `false`, so excluded paths no
longer set `I18n.locale` unless the host opts back in.

### Security

- Require Roda's `:route_csrf` plugin at load, an unprotected switcher
  POST can pin a victim's locale from a cross-site form. Hosts with
  their own CSRF middleware opt out via
  `plugin :locale_kit, require_csrf: false`.

### Fixed

- Mixed-case locales (`:"pt-BR"`) now match Accept-Language headers:
  the new `Configuration#canonical` maps case-insensitive input back to
  the configured symbol, and the detection steps, switcher and
  `set_user_locale` use it instead of symbolizing their input.

- The locale-detection 302 now carries `Cache-Control: no-store` and
  `Vary: Accept-Language, Cookie`, so a CDN caching redirects cannot
  pin one visitor's locale for everyone behind it.

- A raising `current_user_resolver` no longer 500s the request: the
  error is logged at warn and the user treated as anonymous, same
  resilience as the user-locale and geo resolvers.

- Generated links under a mounted app (`add_script_name`) put the locale
  prefix before SCRIPT_NAME (`/sv/app/users`), a 404 under the mount;
  `localized_url` now keeps SCRIPT_NAME in front (`/app/sv/users`),
  matching the middleware's redirect shape.
- Named `*_url` helpers (from `url:` / `url_only:`) now carry the locale
  prefix; Roda builds them on the private `_*_path`, so only the path
  siblings were localized. Custom `url:` method names covered too, and
  the new `localized_absolute_url` helper is public.

- The middleware restores the previous `I18n.locale` when the response
  body closes, pooled app-server threads no longer carry one request's
  locale into the next.

- `default_locale=` adds the value to `I18n.available_locales`, so
  `I18n.with_locale` on the default locale cannot raise
  `InvalidLocale`.

### Changed

- **Breaking**: `detect_on_excluded_paths` now defaults to `false` —
  excluded paths (assets, `/api`, ...) pass through without running
  the detection cascade, which calls `current_user_resolver` (a
  session lookup in most hosts) on every such request. Set it to
  `true` to restore the old behavior where excluded paths need
  `I18n.locale`.

- The cookie detection step checks the raw Cookie header before asking
  Rack to parse it, requests without the preference cookie skip the
  parse.

## [1.0.0] - 2026-12-03

### Added

- Initial release, see the README for what the gem does
