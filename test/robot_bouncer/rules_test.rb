require "test_helper"
require "open3"

class RobotBouncer::RulesTest < ActiveSupport::TestCase
  include RackAttackState

  # Other tests clear the rules, so this looks at an app that has only just booted.
  test "nothing is registered until the app asks for it" do
    script = File.expand_path("../support/print_rules.rb", __dir__)
    output, errors, status = Open3.capture3({ "RAILS_ENV" => "test" }, RbConfig.ruby, script)

    assert status.success?, errors
    assert_equal({ "rules" => [], "logging" => false }, JSON.parse(output))
  end

  test "each method registers only its own rules, after those already there" do
    Rack::Attack.throttle("contacts/ip", limit: 5, period: 10.minutes) { }
    RobotBouncer::Rules.limit_requests
    assert_equal %w[ contacts/ip requests/post/ip requests/ip ], Rack::Attack.throttles.keys

    RobotBouncer::Rules.limit_sign_ins
    assert_equal %w[ contacts/ip requests/post/ip requests/ip logins/ip logins/ip_and_email ], Rack::Attack.throttles.keys
    assert_empty Rack::Attack.blocklists

    RobotBouncer::Rules.block_scanners
    assert_equal [ "fail2ban scanners" ], Rack::Attack.blocklists.keys

    RobotBouncer::Rules.block_payloads
    assert_equal [ "fail2ban scanners", "fail2ban payloads" ], Rack::Attack.blocklists.keys
    assert_equal 5, Rack::Attack.throttles.size
  end

  test "the default limits" do
    RobotBouncer::Rules.limit_requests
    RobotBouncer::Rules.limit_sign_ins

    assert_equal({
      "requests/post/ip" => [ 60, 600 ],
      "requests/ip" => [ 600, 600 ],
      "logins/ip" => [ 40, 600 ],
      "logins/ip_and_email" => [ 10, 600 ]
    }, Rack::Attack.throttles.transform_values { |throttle| [ throttle.limit, throttle.period ] })
  end
end
