# frozen_string_literal: true

require 'i18n'

require 'locale_kit/version'
require 'locale_kit/country_languages'
require 'locale_kit/configuration'
require 'locale_kit/detector'
require 'locale_kit/middleware'
require 'locale_kit/helpers'

# URL-prefix locale handling for Ruby web apps: serves a multilingual site
# under +/sv/+, +/en/+ style URLs without the locale appearing in any route.
# Roda apps load Roda::RodaPlugins::LocaleKit (<tt>plugin :locale_kit</tt>);
# any Rack app can +use LocaleKit::Middleware+ directly.  See README.md for
# the full guide and LocaleKit::Configuration for all settings.
module LocaleKit
  class << self
    # Yields the singleton Configuration and returns it.  Call at boot;
    # repeated calls merge into the same configuration.
    def configure
      yield configuration if block_given?
      @detector = nil
      configuration
    end

    # The process-wide Configuration, created with defaults on first access.
    def configuration
      @configuration ||= Configuration.new
    end

    # Shortcut for <tt>configuration.logger</tt>.
    def logger
      configuration.logger
    end

    # Runs the detection cascade for a Rack +request+; always returns a
    # locale Symbol.  +user+ is forwarded to the user-preference step.
    def detect(request, user: nil)
      (@detector ||= Detector.new(configuration)).detect(request, user: user)
    end

    # Splits +path+ into <tt>[locale, remaining_path]</tt> when the first
    # segment is a supported locale, or <tt>[nil, path]</tt> otherwise.
    def split_locale_prefix(path, config = configuration)
      config.locale_path_prefixes.each do |exact_prefix, slash_prefix, locale|
        return [locale, '/'] if path == exact_prefix
        return [locale, path.byteslice(exact_prefix.length..)] if path.start_with?(slash_prefix)
      end

      [nil, path]
    end

    # Returns +path+ with any supported-locale prefix removed; unsupported
    # prefixes are left intact.
    def strip_locale_prefix(path, config = configuration)
      locale, remaining = split_locale_prefix(path, config)
      locale ? remaining : path
    end

    # Returns +path+ prefixed with +locale+, stripping any existing
    # supported-locale prefix first so paths are never double-prefixed.
    #
    #   LocaleKit.localize_path(:sv, '/en/users')  # => '/sv/users'
    #   LocaleKit.localize_path(:sv, '/')          # => '/sv'
    def localize_path(locale, path, config = configuration)
      stripped = strip_locale_prefix(path, config)
      stripped == '/' ? "/#{locale}" : "/#{locale}#{stripped}"
    end

    # Returns +true+ when +path+ matches Configuration#excluded_paths.
    # String entries match as path prefixes; Regexps match the full path.
    def excluded_path?(path, config = configuration)
      return true if config.excluded_path_prefixes.include?(path) ||
                     path.start_with?(*config.excluded_path_prefix_slashes)

      config.excluded_path_regexps.any? { it.match?(path) }
    end

    # Replaces the configuration with a fresh default one.  For test hooks.
    def reset! # :nodoc:
      @configuration = Configuration.new
      @detector = nil
    end
  end

  # Base class for all locale_kit errors.
  class LocaleKitError < StandardError; end

  # Raised at plugin load for a setup that would silently half-work.
  class ConfigurationError < LocaleKitError; end
end
