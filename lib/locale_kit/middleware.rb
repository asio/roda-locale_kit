# frozen_string_literal: true

require 'rack/body_proxy'

module LocaleKit
  # Rack middleware that performs the URL-prefix locale handling.  The Roda
  # plugin inserts it automatically; any Rack app can +use+ it directly.
  #
  # Per request:
  #
  # 1. Excluded path: pass through untouched; with
  #    Configuration#detect_on_excluded_paths detection still runs so
  #    +I18n.locale+ is set there too.
  # 2. Supported locale prefix (+/sv/...+): strip it from +PATH_INFO+, set
  #    the locale, pass downstream.
  # 3. Otherwise: detect.  HTML +GET+ requests get a 302 to
  #    <tt>/{locale}{path}</tt> (query string and +SCRIPT_NAME+ preserved);
  #    everything else passes through with the locale set in place.
  #
  # Sets <tt>env['locale_kit.locale']</tt> and +I18n.locale+ (when I18n is
  # loaded) on every request it detects or extracts a locale for.
  class Middleware
    def initialize(app)
      @app = app
    end

    # +I18n.locale+ is thread-local and app-server threads are pooled;
    # the previous value is restored when the response body closes, so
    # no later request on the thread sees this one's locale.
    def call(env)
      previous = I18n.locale
      status, headers, body = dispatch(env)
      [status, headers, Rack::BodyProxy.new(body) { I18n.locale = previous }]
    rescue StandardError
      I18n.locale = previous
      raise
    end

    private

    def dispatch(env)
      path = env['PATH_INFO']
      config = LocaleKit.configuration

      if LocaleKit.excluded_path?(path, config)
        if config.detect_on_excluded_paths
          request = Rack::Request.new(env)
          apply_locale(env, LocaleKit.detect(request, user: current_user(config, env)))
        end
        return @app.call(env)
      end

      locale, remaining = LocaleKit.split_locale_prefix(path, config)

      if locale
        env['PATH_INFO'] = remaining
        apply_locale(env, locale)
        @app.call(env)
      else
        detect_and_dispatch(env, config, path)
      end
    end

    # No supported prefix: detect, then redirect HTML GETs to the
    # localized path and pass everything else through with the locale
    # applied in place.
    def detect_and_dispatch(env, config, path)
      request = Rack::Request.new(env)
      detected = LocaleKit.detect(request, user: current_user(config, env))
      apply_locale(env, detected)

      if env['REQUEST_METHOD'] == 'GET' && wants_html?(env)
        redirect_to_localized(env, detected, path)
      else
        @app.call(env)
      end
    end

    # Resolver errors are logged at warn and treated as "anonymous",
    # same resilience as the user/geo steps — locale detection must
    # never take the request down.
    def current_user(config, env)
      config.current_user_resolver&.call(env)
    rescue StandardError => e
      config.logger&.warn("[locale_kit] current_user_resolver raised #{e.class}: #{e.message}")
      nil
    end

    # i18n is a hard dependency required by locale_kit.rb, so no guard.
    def apply_locale(env, locale)
      env['locale_kit.locale'] = locale
      I18n.locale = locale
    end

    def wants_html?(env)
      accept = env['HTTP_ACCEPT'].to_s
      return true if accept.empty?

      accept.include?('text/html') || accept.include?('*/*')
    end

    # The target depends on per-user state (cookie, Accept-Language,
    # client IP), so the 302 must never be served from a shared cache —
    # CDNs configured to cache redirects would pin one visitor's
    # language for everyone behind the edge node.
    def redirect_to_localized(env, locale, path)
      target = "#{env['SCRIPT_NAME']}/#{locale}#{path unless path == '/'}"
      query_string = env['QUERY_STRING'].to_s
      target += "?#{query_string}" unless query_string.empty?

      [302,
       { 'location'       => target,
         'content-type'   => 'text/html',
         'content-length' => '0',
         'cache-control'  => 'no-store',
         'vary'           => 'Accept-Language, Cookie' },
       []]
    end
  end
end
