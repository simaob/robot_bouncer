require "test_helper"

class RobotBouncer::BlockPayloadsTest < ActiveSupport::TestCase
  include RackAttackState

  MARKERS = %w[
    __proto__ constructor:constructor process.mainModule.require child_process NEXT_REDIRECT vuln_test_1
  ]

  setup { RobotBouncer::Rules.block_payloads }

  test "a marker is refused in the path, the query or the body" do
    MARKERS.each do |marker|
      [ [ "/#{marker}", {} ], [ "/", { query: "a=#{marker}" } ], [ "/", { method: "POST", input: "a=#{marker}" } ] ].each do |path, request|
        Rack::Attack.cache.store.clear

        assert_equal "fail2ban payloads", refused_by(path, **request), "#{marker} in #{path} #{request}"
      end
    end
  end

  test "a percent-encoded marker is refused in the path, the query or the body" do
    %w[ %5F%5Fproto%5F%5F %5f%5fPROTO%5f%5f child%5Fprocess constructor%3Aconstructor %63hild_process ].each do |marker|
      [ [ "/#{marker}", {} ], [ "/", { query: "a=#{marker}" } ], [ "/", { method: "POST", input: "a=#{marker}" } ] ].each do |path, request|
        Rack::Attack.cache.store.clear

        assert_equal "fail2ban payloads", refused_by(path, **request), "#{marker} in #{path} #{request}"
      end
    end
  end

  test "markers are decoded only once" do
    assert_nil refused_by("/", query: "a=%255F%255Fproto%255F%255F")
  end

  test "ordinary encoded text is let through" do
    5.times do
      assert_nil refused_by("/caf%C3%A9", method: "POST", query: "q=a%20b%26c", input: "note=100%25+of+the+prototype%0D%0A")
    end
  end

  test "bad bytes do not raise, nor hide a marker" do
    texts = [ "%FF", "%zz", "%", "%00", "\xFF".b, "caf\u00E9", "caf%C3%A9" ]

    texts.product(texts, texts).each do |path, query, body|
      Rack::Attack.cache.store.clear
      request = { method: "POST", query: query }

      assert_nil refused_by("/#{path}", input: body.b, **request), [ path, query, body ].inspect
      assert_equal "fail2ban payloads", refused_by("/#{path}", input: "#{body}&__proto__".b, **request), [ path, query, body ].inspect
    end
  end

  test "ordinary requests are let through" do
    5.times { assert_nil refused_by("/", method: "POST", query: "page=1", input: "note=the prototype of a constructor") }
    5.times { assert_nil refused_by("/", method: "POST", input: "\xFF\x00".b) }
  end

  test "only bodies under 8,000 bytes are read" do
    assert_equal "fail2ban payloads", refused_by("/", method: "POST", input: "child_process".ljust(7_999))
    assert_nil refused_by("/", method: "POST", input: "child_process".ljust(8_000))
  end

  test "the app can still read the body" do
    env = env_for("/", method: "POST", input: "note=hello")
    app = ->(app_env) { [ 200, {}, [ app_env["rack.input"].read ] ] }

    assert_equal [ "note=hello" ], Rack::Attack.new(app).call(env).last
  end

  test "a body that cannot be read is let through" do
    unreadable = Object.new
    def unreadable.rewind = raise(IOError)

    assert_nil refused_by("/", method: "POST", "rack.input" => unreadable, "CONTENT_LENGTH" => "10")
    assert_nil refused_by("/", method: "POST", "rack.input" => nil, "CONTENT_LENGTH" => "10")
  end

  test "two payloads ban the address from every page for an hour" do
    refused_by("/", query: "__proto__")
    assert_nil refused_by("/")

    travel 9.minutes
    refused_by("/", query: "__proto__")
    assert_equal "fail2ban payloads", refused_by("/")
    assert_nil refused_by("/", address: "203.0.113.6")

    travel 59.minutes
    assert_equal "fail2ban payloads", refused_by("/")

    travel 1.minute
    assert_nil refused_by("/")
  end

  test "payloads in separate periods do not add up" do
    refused_by("/", query: "__proto__")
    travel 10.minutes
    refused_by("/", query: "__proto__")

    assert_nil refused_by("/")
  end

  test "an address can be unbanned" do
    2.times { refused_by("/", query: "__proto__") }
    Rack::Attack::Fail2Ban.reset("payloads-203.0.113.5", findtime: 10.minutes)

    assert_nil refused_by("/")
  end

  test "custom limits" do
    Rack::Attack.clear_configuration
    RobotBouncer::Rules.block_payloads maxretry: 1, findtime: 1.minute, bantime: 5.minutes

    refused_by("/", query: "__proto__")
    assert_equal "fail2ban payloads", refused_by("/")

    travel 5.minutes
    assert_nil refused_by("/")
  end
end
