# frozen_string_literal: true

require 'logger'

module LocaleKit
  # Configuration container, accessed via LocaleKit.configure.  One instance
  # per process; set values at boot and treat as immutable afterwards.  See
  # the README's configuration reference for the attribute guide.
  class Configuration
    # Supported locale Symbols.  See available_locales=.
    attr_reader :available_locales

    # Final fallback locale Symbol in the detection cascade.
    attr_reader :default_locale

    # Name of the locale-preference cookie.  Default: <tt>'locale'</tt>.
    attr_accessor :cookie_name

    # Cookie +Max-Age+ in seconds.  Default: one year.
    attr_accessor :cookie_max_age

    # String and/or Regexp entries that bypass locale handling.
    # See LocaleKit.excluded_path? for match semantics.
    attr_reader :excluded_paths

    # Whether the middleware runs detection on excluded paths (default
    # +false+, the cascade calls the host's resolvers on every asset
    # request).  Set +true+ when excluded paths render locale-dependent
    # content.
    attr_accessor :detect_on_excluded_paths

    # Precompiled exclusions used by LocaleKit.excluded_path?: exact
    # prefixes (trailing slash chomped), the same with a slash appended,
    # and the Regexp entries.
    attr_reader :excluded_path_prefixes
    attr_reader :excluded_path_prefix_slashes, :excluded_path_regexps

    # Precompiled locale-prefix triples used by LocaleKit.split_locale_prefix.
    attr_reader :locale_path_prefixes

    # ISO 3166-1 alpha-2 country code (uppercase String) → language Symbol,
    # used by the geo step.  Default: LocaleKit::COUNTRY_LANGUAGES.
    attr_accessor :country_language_map

    # Logger-compatible object used to surface resolver exceptions at
    # +warn+ level.  Default: <tt>Logger.new($stdout)</tt>.
    attr_accessor :logger

    def initialize
      @default_locale           = :en
      @cookie_name              = 'locale'
      @cookie_max_age           = 365 * 24 * 60 * 60 # one year
      @detect_on_excluded_paths = false
      @geo_resolver             = nil
      @user_locale_resolver     = nil
      @current_user_resolver    = nil
      @country_language_map     = LocaleKit::COUNTRY_LANGUAGES
      @logger                   = ::Logger.new($stdout)
      self.available_locales    = [:en]
      self.excluded_paths       = ['/assets', '/api', '/favicon.ico', '/robots.txt', '/sitemap.xml']
    end

    # Sets the supported locales (strings or symbols; coerced to symbols)
    # and precomputes the path prefixes and the supports? lookup.  The
    # locales are also added to +I18n.available_locales+ (union, the
    # host's own extras stay), otherwise +I18n.locale = :sv+ raises
    # I18n::InvalidLocale the moment the middleware applies a locale the
    # host forgot to register with I18n.
    def available_locales=(value)
      @available_locales = Array(value).map(&:to_sym).freeze
      I18n.available_locales |= @available_locales
      @available_locale_lookup = @available_locales.each_with_object({}) do |locale, lookup|
        lookup[locale] = locale
        lookup[locale.to_s] = locale
        # Accept-Language tags are case-insensitive (and the detector
        # downcases them); map the downcased spelling back to the
        # canonical symbol so :"pt-BR" matches a pt-br header.
        lookup[locale.to_s.downcase] = locale
      end.freeze
      @locale_path_prefixes = @available_locales.map do |locale|
        prefix = "/#{locale}"
        [prefix, "#{prefix}/", locale]
      end.freeze
    end

    # Sets the default locale (string or symbol; coerced to symbol) and
    # adds it to +I18n.available_locales+, a default outside
    # available_locales would otherwise raise I18n::InvalidLocale on
    # every request that falls through the cascade.
    def default_locale=(value)
      @default_locale = value.to_sym
      I18n.available_locales |= [@default_locale]
    end

    # Sets the excluded paths, normalizing String entries once so
    # request-time matching does not allocate.
    def excluded_paths=(value)
      @excluded_paths = Array(value)
      strings, regexps = @excluded_paths.partition { !it.is_a?(Regexp) }
      @excluded_path_prefixes = strings.map { it.to_s.chomp('/') }.freeze
      @excluded_path_prefix_slashes = @excluded_path_prefixes.map { "#{it}/" }.freeze
      @excluded_path_regexps = regexps.freeze
    end

    # Reader/writer pair: pass a block to set, call bare to read.  The block
    # receives the current user (from current_user_resolver) and returns a
    # locale symbol/string or +nil+.  Errors are logged and swallowed.
    def user_locale_resolver(&block)
      @user_locale_resolver = block if block
      @user_locale_resolver
    end

    # Reader/writer pair.  The block receives an IP string and returns an
    # ISO 3166-1 alpha-2 country code (case-insensitive) or +nil+.  Errors
    # are logged and swallowed.
    def geo_resolver(&block)
      @geo_resolver = block if block
      @geo_resolver
    end

    # Reader/writer pair.  The block receives the Rack +env+ and returns an
    # opaque user object (forwarded to user_locale_resolver) or +nil+.
    # Called once per request — keep it cheap (session lookup, not an
    # uncached database hit).
    def current_user_resolver(&block)
      @current_user_resolver = block if block
      @current_user_resolver
    end

    # Returns +true+ when +locale+ (string or symbol) is in
    # +available_locales+; +false+ for +nil+.  One hash lookup, no +to_sym+
    # on unvalidated input.
    def supports?(locale)
      return false if locale.nil?

      @available_locale_lookup.key?(locale)
    end

    # The canonical configured locale Symbol for +value+ (symbol or
    # string, case-insensitive for strings), or +nil+ when unsupported.
    # The lookup counterpart of supports?: detection steps use it so a
    # pt-br cookie or header maps back to a configured :"pt-BR" instead
    # of becoming a wrong-case symbol.
    def canonical(value)
      return nil if value.nil?

      @available_locale_lookup[value] || @available_locale_lookup[value.to_s.downcase]
    end
  end
end
