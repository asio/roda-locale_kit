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
    #     plugin :locale_kit
    #   end
    #
    # The switcher sets the locale cookie and redirects to +return_to+,
    # which must be an app-relative path starting with +/+ — anything else
    # (absolute URLs, non-String values, missing) falls back to +/+.
    # Unsupported locales get a 404.
    module LocaleKit
      def self.load_dependencies(app)
        app.plugin :path
        app.plugin :hash_branches
        app.plugin :cookies
        app.plugin :link_to
      end

      def self.configure(app)
        return if app.opts[:locale_kit]

        app.opts[:locale_kit] = true

        app.use ::LocaleKit::Middleware

        app.hash_branch('locale') do |r|
          r.post(String) do |target|
            # Enforced only when :route_csrf is loaded; a forged POST
            # could otherwise pin a victim's locale.
            check_csrf! if respond_to?(:check_csrf!)
            target_locale = target.to_sym

            if ::LocaleKit.configuration.supports?(target_locale)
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
        # Wraps named-route helpers from the +:path+ plugin (e.g.
        # +users_path+) to return locale-prefixed paths.  Class-form
        # registrations and +:url_only+ pass through; the object form is
        # handled by InstanceMethods#path.
        def path(name, path = nil, opts = OPTS, &)
          result = super
          return result if name.is_a?(Class)
          return result if opts.is_a?(Hash) && opts[:url_only]

          meth = (opts.is_a?(Hash) && opts[:name]) || "#{name}_path"
          return result unless method_defined?(meth)

          original = instance_method(meth)
          define_method(meth) do |*args, &blk|
            generated = original.bind_call(self, *args, &blk)
            generated.is_a?(String) ? localized_url(generated) : generated
          end
          result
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
