require "test_helper"

class RobotBouncer::LimitRequestsTest < ActiveSupport::TestCase
  include RackAttackState

  test "the request after the limit is refused, for that address and period only" do
    RobotBouncer::Rules.limit_requests

    600.times { assert_nil refused_by("/") }

    assert_equal "requests/ip", refused_by("/other")
    assert_nil refused_by("/", address: "203.0.113.6")

    travel 10.minutes
    assert_nil refused_by("/")
  end

  test "posts have a lower limit of their own" do
    RobotBouncer::Rules.limit_requests

    60.times { assert_nil refused_by("/", method: "POST") }

    assert_equal "requests/post/ip", refused_by("/", method: "POST")
    assert_nil refused_by("/")
  end

  test "requests left out count towards neither limit" do
    RobotBouncer::Rules.limit_requests per_address: 2, posts_per_address: 1,
      except: ->(request) { request.post? && request.path == "/page_views" }

    5.times { assert_nil refused_by("/page_views", method: "POST") }

    assert_nil refused_by("/", method: "POST")
    assert_equal "requests/post/ip", refused_by("/", method: "POST")
    assert_nil refused_by("/page_views")
    assert_equal "requests/ip", refused_by("/page_views")
    assert_nil refused_by("/page_views", method: "POST")
  end

  test "custom limits and period" do
    RobotBouncer::Rules.limit_requests per_address: 3, posts_per_address: 1, period: 1.minute

    assert_nil refused_by("/", method: "POST")
    assert_equal "requests/post/ip", refused_by("/", method: "POST")
    2.times { assert_nil refused_by("/") }
    assert_equal "requests/ip", refused_by("/")

    travel 1.minute
    assert_nil refused_by("/", method: "POST")
  end
end
