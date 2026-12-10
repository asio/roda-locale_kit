# frozen_string_literal: true

module LocaleKit
  # Walks the detection cascade and returns the first locale found, falling
  # back to +config.default_locale+.  Default order: user preference,
  # cookie, +Accept-Language+, IP geolocation.
  #
  # Chain entries are Symbols naming the built-in steps below, or callables
  # receiving <tt>(request, user, config)</tt> and returning a supported
  # locale Symbol or +nil+ to fall through:
  #
  #   subdomain = ->(request, _user, config) do
  #     sub = request.host.split('.').first.to_sym
  #     sub if config.supports?(sub)
  #   end
  #   Detector.new(config, chain: [subdomain, *Detector::DEFAULT_CHAIN])
  class Detector
    DEFAULT_CHAIN = %i[user_preference cookie accept_language ip_geolocation].freeze

    def initialize(config, chain: DEFAULT_CHAIN)
      @config       = config
      @chain        = chain
      @cookie_probe = "#{config.cookie_name}="
    end

    # Returns the first locale a chain step yields, or +default_locale+.
    # +user+ is the object from Configuration#current_user_resolver.
    def detect(request, user: nil)
      @chain.each do |step|
        locale = step.is_a?(Symbol) ? send(step, request, user) : step.call(request, user, @config)
        return locale if locale
      end
      @config.default_locale
    end

    private

    # Locale stored on the logged-in user, via user_locale_resolver.
    # Resolver errors are logged at warn and treated as "no preference."
    def user_preference(_request, user)
      return unless user && @config.user_locale_resolver

      @config.canonical(@config.user_locale_resolver.call(user))
    rescue StandardError => e
      @config.logger&.warn("[locale_kit] user_locale_resolver raised #{e.class}: #{e.message}")
      nil
    end

    # Locale from the preference cookie.  The raw-header probe avoids
    # Rack's cookie parsing when the cookie can't be present.
    def cookie(request, _user)
      header = request.env['HTTP_COOKIE']
      return unless header && cookie_in_header?(header)

      @config.canonical(request.cookies[@config.cookie_name])
    end

    # Allocation-free search for the cookie name at a boundary (start,
    # +;+ or space), so e.g. +locale2+ does not trigger a parse for
    # +locale+.  A memoized regex costs 3x per call.
    def cookie_in_header?(header)
      idx = header.index(@cookie_probe)
      while idx
        return true if idx.zero?

        prev = header.getbyte(idx - 1)
        return true if [0x3B, 0x20].include?(prev) # ';' or ' '

        idx = header.index(@cookie_probe, idx + 1)
      end
      false
    end

    # Highest-ranked supported tag from Accept-Language; a tag falls back
    # to its base language (en-us → en) before losing its turn.
    def accept_language(request, _user)
      header = request.env['HTTP_ACCEPT_LANGUAGE']
      return if header.nil? || header.empty?

      ranked(header).each do |tag|
        locale = @config.canonical(tag) || @config.canonical(tag.split('-').first)
        return locale if locale
      end
      nil
    end

    # Request IP → country via geo_resolver → language via
    # country_language_map.  Resolver errors are logged at warn and
    # treated as "unknown."
    def ip_geolocation(request, _user)
      return unless @config.geo_resolver

      country = @config.geo_resolver.call(request.ip)
      return unless country

      @config.canonical(@config.country_language_map[country.to_s.upcase])
    rescue StandardError => e
      @config.logger&.warn("[locale_kit] geo_resolver raised #{e.class}: #{e.message}")
      nil
    end

    # Tags ordered by descending quality.  Splits on +;+ and strips so
    # RFC 9110 optional whitespace (<tt>en; q=0.8</tt>) parses like the
    # compact form; +q=0+ means "not acceptable" and is dropped.
    def ranked(header)
      weighted = header.split(',').filter_map do |part|
        tag, _, params = part.partition(';')
        tag = tag.strip.downcase
        next if tag.empty?

        q = params[/q\s*=\s*([\d.]+)/, 1]&.to_f || 1.0
        next if q <= 0

        [tag, q]
      end

      weighted.sort_by { |_, q| -q }.map(&:first)
    end
  end
end
