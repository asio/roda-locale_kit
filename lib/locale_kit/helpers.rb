# frozen_string_literal: true

require 'uri'

module LocaleKit
  # Instance methods for the routing/view scope.  The Roda plugin mixes
  # this in automatically; non-Roda apps can include it wherever +request+
  # and +response+ are available.
  module Helpers
    # Matches strings that are not app-relative paths — any URI scheme
    # (+https:+, +mailto:+, +sms:+, ...) or protocol-relative +//host+.
    # Such strings pass through localized_url unchanged.
    EXTERNAL_URL = %r{\A(?:[a-z][a-z0-9+.-]*:|//)}i

    # The locale active for the current request, from
    # <tt>env['locale_kit.locale']</tt>; falls back to +I18n.locale+
    # outside a middleware-wrapped request.
    def current_locale
      request.env['locale_kit.locale'] || I18n.locale
    end

    # All supported locales, in configured order.
    def available_locales
      LocaleKit.configuration.available_locales
    end

    # Returns +path+ with the current (or given) locale prefix prepended,
    # replacing any existing supported-locale prefix.  External URLs
    # (EXTERNAL_URL) and excluded paths pass through unchanged.  A path
    # starting with the request's SCRIPT_NAME keeps it in front of the
    # locale (+/app/users+ → +/app/sv/users+), matching the middleware's
    # redirect shape — Roda's +add_script_name+ helpers generate such
    # paths.
    def localized_url(path, locale: current_locale)
      str = path.to_s
      return str if str.match?(EXTERNAL_URL)

      config = LocaleKit.configuration
      script, rest = split_script_name(str)
      return str if LocaleKit.excluded_path?(rest, config)

      "#{script}#{LocaleKit.localize_path(locale, rest, config)}"
    end

    # Returns an absolute URL with its path portion locale-prefixed via
    # localized_url; everything else (scheme, host, port, query,
    # fragment) is kept.  Unparseable input passes through unchanged.
    def localized_absolute_url(url, locale: current_locale)
      uri = URI.parse(url)
      uri.path = localized_url(uri.path, locale: locale)
      uri.to_s
    rescue URI::InvalidURIError
      url
    end

    # Persists +locale+ in the preference cookie (SameSite=Lax, readable by
    # client-side switchers) and sets +I18n.locale+ for the rest of the
    # request.  Unsupported values are silently ignored.
    def set_user_locale(locale) # rubocop:disable Naming/AccessorMethodName -- public API, a verb phrase with side effects, not an attribute writer
      locale = locale.to_sym
      return unless LocaleKit.configuration.supports?(locale)

      response.set_cookie(
        LocaleKit.configuration.cookie_name,
        value:     locale.to_s,
        path:      '/',
        max_age:   LocaleKit.configuration.cookie_max_age,
        secure:    request.ssl?,
        same_site: :lax,
        httponly:  false
      )

      I18n.locale = locale
    end

    # The current request path under a different locale prefix.  Useful for
    # hreflang tags and custom switchers.
    def path_with_locale(locale)
      LocaleKit.localize_path(locale, request.path_info)
    end

    private

    # Splits +str+ into <tt>[script_name, app_relative_path]</tt> when it
    # starts with the request's SCRIPT_NAME, or <tt>['', str]</tt>.
    def split_script_name(str)
      script = request.script_name.to_s
      return ['', str] if script.empty?
      return [script, '/'] if str == script
      return ['', str] unless str.start_with?("#{script}/")

      [script, str.byteslice(script.length..)]
    end
  end
end
