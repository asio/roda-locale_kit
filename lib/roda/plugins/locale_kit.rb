# frozen_string_literal: true

require 'locale_kit'

class Roda
  module RodaPlugins
    # The +:locale_kit+ plugin wires LocaleKit into a Roda app: it inserts
    # LocaleKit::Middleware, mounts a <tt>POST /locale/:locale</tt> switcher
    # route, mixes LocaleKit::Helpers into the routing scope, and wraps the
    # +:path+ plugin's helpers (named routes, object form, +url+, and
    # +link_to+) so generated links carry the current locale prefix.
    # Loading the plugin twice is a no-op.  Configure via LocaleKit.configure;
    # see README.md for the guide.
    #
    #   class App < Roda
    #     plugin :sessions, secret: ENV.fetch('SESSION_SECRET')
    #     plugin :route_csrf
    #     plugin :locale_kit
    #   end
    #
    # +:route_csrf+ (with +:sessions+) must be loaded first; without
    # +check_csrf!+ the plugin refuses to load.  Hosts whose CSRF
    # protection lives elsewhere load it with +require_csrf: false+.
    #
    # The switcher sets the locale cookie and redirects to +return_to+,
    # which must be an app-relative path starting with +/+ — anything else
    # (absolute URLs, non-String values, missing) falls back to +/+.
    # Unsupported locales get a 404.
    module LocaleKit
      def self.load_dependencies(app, _opts = {})
        app.plugin :path
        app.plugin :hash_branches
        app.plugin :cookies
        app.plugin :link_to
      end

      # Raises unless +check_csrf!+ is defined, the switcher must not
      # accept forged cross-site posts.  +require_csrf: false+ opts out
      # when other middleware handles CSRF.
      def self.require_csrf!(app)
        return if app.method_defined?(:check_csrf!) || app.private_method_defined?(:check_csrf!)

        raise ::LocaleKit::ConfigurationError,
              'locale_kit requires Roda\'s :route_csrf plugin — load `plugin :sessions, ' \
              'secret: ...` and `plugin :route_csrf` before `plugin :locale_kit` ' \
              '(or pass `require_csrf: false` if other middleware handles CSRF)'
      end

      def self.configure(app, opts = {})
        return if app.opts[:locale_kit]

        app.opts[:locale_kit] = true
        require_csrf!(app) unless opts[:require_csrf] == false

        app.use ::LocaleKit::Middleware

        app.hash_branch('locale') do |r|
          r.post(String) do |target|
            # respond_to? only matters under require_csrf: false
            check_csrf! if respond_to?(:check_csrf!, true)
            target_locale = ::LocaleKit.configuration.canonical(target)

            if target_locale
              set_user_locale(target_locale)
              return_to = r.params['return_to']
              return_to = '/' unless return_to.is_a?(String) && return_to.start_with?('/')
              r.redirect(::LocaleKit.localize_path(target_locale, return_to))
            else
              response.status = 404
              ''
            end
          end
        end
      end

      module ClassMethods
        # Wraps named-route helpers from the +:path+ plugin to return
        # locale-prefixed results: the path method (e.g. +users_path+)
        # through Helpers#localized_url, and the url method (+users_url+
        # from +url: true+ / +url_only: true+, or the custom +:url+ name)
        # through Helpers#localized_absolute_url — Roda builds +*_url+ on
        # the private +_*_path+, so wrapping the path method alone would
        # leave absolute URLs unprefixed.  Class-form registrations pass
        # through; the object form is handled by InstanceMethods#path.
        def path(name, path = nil, opts = OPTS, &)
          result = super
          return result if name.is_a?(Class)

          opts = path if path.is_a?(Hash) # the path(name, opts_hash) form
          opts = OPTS unless opts.is_a?(Hash)

          wrap_localized(opts[:name] || "#{name}_path", :localized_url) unless opts[:url_only]
          wrap_localized(url_method_name(name, opts), :localized_absolute_url)

          result
        end

        private

        # The url helper's name, mirroring how the :path plugin derives
        # it, or nil when the registration defines no url method.
        def url_method_name(name, opts)
          url = opts[:url]
          return unless url || opts[:url_only]

          url.is_a?(String) || url.is_a?(Symbol) ? url : "#{name}_url"
        end

        def wrap_localized(meth, localizer)
          return unless meth && method_defined?(meth)

          original = instance_method(meth)
          define_method(meth) do |*args, &blk|
            generated = original.bind_call(self, *args, &blk)
            generated.is_a?(String) ? send(localizer, generated) : generated
          end
        end
      end

      module InstanceMethods
        include ::LocaleKit::Helpers

        # Auto-localizes the object form +path(@obj)+; +url+ inherits the
        # prefix because the +:path+ plugin builds it on top of +path+.
        def path(*args, &)
          generated = super
          generated.is_a?(String) ? localized_url(generated) : generated
        end

        # Auto-localizes String hrefs; Symbol and object hrefs are already
        # covered by the +path+ overrides.
        def link_to(body, href, attributes = OPTS)
          href = localized_url(href) if href.is_a?(String)
          super
        end
      end
    end

    register_plugin(:locale_kit, LocaleKit)
  end
end
