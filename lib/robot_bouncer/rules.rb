require "cgi/escape"
require "digest"

module RobotBouncer
  # Each method registers its Rack::Attack rules when called. Throttles are checked in the order they are
  # registered, up to the first that refuses.
  module Rules
    # Looked for in the path with a slash added, so those that end in one match only the end of a segment. The
    # others match how a segment starts.
    SCANNED_PATHS = %w[
      .env/ .php/
      /.git /.svn /.hg /.ds_store /.ssh /id_rsa/ /id_rsa. /etc/passwd
      /wp-admin/ /wp-login/ /phpmyadmin/ /pma/ /server-status/
    ].freeze
    # Also with something added to get past filters: /..;/ /..%00/ /..%c0%af or /....//, which Rack::Attack
    # squeezes into /..../.
    PARENT_FOLDER = %r{/\.\.(\.\./|[^a-z0-9._-])}
    PAYLOAD_MARKERS = %w[
      __proto__ constructor:constructor process.mainmodule.require child_process next_redirect vuln_test_
    ].freeze
    PAYLOAD_BODY_LIMIT = 8_000

    class << self
      def limit_requests(per_address: 600, posts_per_address: 60, period: 10.minutes, except: ->(_request) { false })
        Rack::Attack.throttle("requests/post/ip", limit: posts_per_address, period: period) do |request|
          request.ip if request.post? && !except.call(request)
        end

        Rack::Attack.throttle("requests/ip", limit: per_address, period: period) do |request|
          request.ip unless except.call(request)
        end
      end

      # The limit per address goes first, to count what the next one refuses. There is none per email alone,
      # which would let a stranger lock someone out.
      def limit_sign_ins(path: "/users/sign_in", per_address: 40, per_address_and_email: 10, period: 10.minutes)
        Rack::Attack.throttle("logins/ip", limit: per_address, period: period) do |request|
          request.ip if SignInAttempt.new(request, path: path).made?
        end

        Rack::Attack.throttle("logins/ip_and_email", limit: per_address_and_email, period: period) do |request|
          attempt = SignInAttempt.new(request, path: path)

          # Digested to keep emails out of the cache.
          if attempt.made? && email = attempt.email
            "#{request.ip}/#{Digest::SHA256.hexdigest(email)}"
          end
        end
      end

      def block_scanners(maxretry: 3, findtime: 10.minutes, bantime: 60.minutes)
        Rack::Attack.blocklist("fail2ban scanners") do |request|
          Rack::Attack::Fail2Ban.filter("scanners-#{request.ip}", maxretry: maxretry, findtime: findtime, bantime: bantime) do
            scanning?(request)
          end
        end
      end

      def block_payloads(maxretry: 2, findtime: 10.minutes, bantime: 60.minutes)
        Rack::Attack.blocklist("fail2ban payloads") do |request|
          Rack::Attack::Fail2Ban.filter("payloads-#{request.ip}", maxretry: maxretry, findtime: findtime, bantime: bantime) do
            suspicious_payload?(request)
          end
        end
      end

      # Returns the subscriber, for ActiveSupport::Notifications.unsubscribe.
      def log_refusals
        ActiveSupport::Notifications.subscribe(/\A(blocklist|throttle)\.rack_attack\z/) do |event|
          request = event.payload[:request]
          match_type, matched = request.env.values_at("rack.attack.match_type", "rack.attack.matched")
          user_agent = request.get_header("HTTP_USER_AGENT").to_s[0, 200]

          Rails.logger.warn("Rack::Attack #{match_type} #{matched} ip=#{request.ip} #{request.request_method} #{request.path} ua=#{user_agent}")
        end
      end

      private
        def scanning?(request)
          path = normalized_path(request)

          SCANNED_PATHS.any? { |scanned| path.include?(scanned) } ||
            path.match?(PARENT_FOLDER) ||
            CGI.unescape(request.query_string.to_s).include?("/etc/passwd")
        end

        # Binary, as downcase raises on invalid UTF-8.
        def normalized_path(request)
          "#{CGI.unescapeURIComponent(request.path.b).b.downcase.tr("\\", "/")}/"
        end

        def suspicious_payload?(request)
          content = [ request.path, request.query_string, small_body(request) ].map(&:b).join("\n")
          contents = [ content, CGI.unescape(content).b ].map(&:downcase)

          PAYLOAD_MARKERS.any? { |marker| contents.any? { |text| text.include?(marker) } }
        end

        # Rewound afterwards, for the app to read.
        def small_body(request)
          if request.content_length.to_i.between?(1, PAYLOAD_BODY_LIMIT - 1)
            request.body.rewind
            request.body.read.to_s
          else
            ""
          end
        rescue
          ""
        ensure
          request.body.rewind rescue nil
        end
    end
  end
end
