require "test_helper"

class RobotBouncer::LogRefusalsTest < ActiveSupport::TestCase
  include RackAttackState

  test "a blocked request is logged once" do
    RobotBouncer::Rules.block_scanners

    assert_equal [ "Rack::Attack blocklist fail2ban scanners ip=203.0.113.5 GET /.env ua=curl/8.0\n" ],
      logged { refused_by("/.env", query: "token=secret", "HTTP_USER_AGENT" => "curl/8.0") }
  end

  test "a throttled request is logged once" do
    RobotBouncer::Rules.limit_requests per_address: 1

    assert_equal [ "Rack::Attack throttle requests/ip ip=203.0.113.5 GET /about ua=\n" ],
      logged { 2.times { refused_by("/about") } }
  end

  test "each refusal of a banned address is logged" do
    RobotBouncer::Rules.block_scanners

    assert_equal 5, logged { 5.times { refused_by("/.env") } }.size
  end

  test "a long user agent is cut" do
    RobotBouncer::Rules.block_scanners

    assert_equal "ua=#{"a" * 200}\n", logged { refused_by("/.env", "HTTP_USER_AGENT" => "a" * 300) }.sole[/ua=.*/m]
  end

  test "requests that are not refused are not logged" do
    RobotBouncer::Rules.block_scanners
    Rack::Attack.safelist("health check") { |request| request.path == "/up" }
    Rack::Attack.track("visits") { true }

    assert_empty logged { %w[ / /up ].each { |path| assert_equal 200, status_of(path) } }
  end

  private
    def logged
      output, logger = StringIO.new, Rails.logger
      Rails.logger = ActiveSupport::Logger.new(output)
      subscriber = RobotBouncer::Rules.log_refusals
      yield
      output.string.lines
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber) if subscriber
      Rails.logger = logger
    end

    def status_of(path)
      Rack::Attack.new(->(_env) { [ 200, {}, [] ] }).call(env_for(path)).first
    end
end
