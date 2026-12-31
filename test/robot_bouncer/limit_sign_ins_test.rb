require "test_helper"

class RobotBouncer::LimitSignInsTest < ActiveSupport::TestCase
  include RackAttackState

  FORM_BODY = { "CONTENT_TYPE" => "application/x-www-form-urlencoded" }
  JSON_BODY = { "CONTENT_TYPE" => "application/json" }
  MULTIPART_BODY = { "CONTENT_TYPE" => "multipart/form-data; boundary=x" }

  setup { RobotBouncer::Rules.limit_sign_ins }

  test "the eleventh attempt on one account from one address is refused" do
    10.times { assert_nil sign_in_refused_by(email: "ana@example.com") }

    assert_equal "logins/ip_and_email", sign_in_refused_by(email: "ana@example.com")
    assert_nil sign_in_refused_by(email: "rui@example.com")
    assert_nil sign_in_refused_by(email: "ana@example.com", address: "203.0.113.6")

    travel 10.minutes
    assert_nil sign_in_refused_by(email: "ana@example.com")
  end

  test "an account is the same one however its email is written" do
    spellings = [ "ana@example.com", "ANA@Example.com", "  ana@example.com\t", "ana@example.com\u0000" ]

    spellings.cycle.first(10).each { |email| assert_nil sign_in_refused_by(email: email), email.inspect }
    spellings.each { |email| assert_equal "logins/ip_and_email", sign_in_refused_by(email: email), email.inspect }
  end

  test "the forty-first attempt over many accounts from one address is refused" do
    40.times { |i| assert_nil sign_in_refused_by(email: "person#{i}@example.com") }

    assert_equal "logins/ip", sign_in_refused_by(email: "person40@example.com")
    assert_nil sign_in_refused_by(email: "person40@example.com", address: "203.0.113.6")
  end

  test "attempts refused for one account count against the address too" do
    40.times { sign_in_refused_by(email: "ana@example.com") }

    assert_equal "logins/ip", sign_in_refused_by(email: "rui@example.com")
  end

  test "opening the sign-in page is not an attempt" do
    50.times { assert_nil sign_in_refused_by(email: "ana@example.com", method: "GET") }

    assert_nil sign_in_refused_by(email: "ana@example.com")
  end

  test "an attempt whose email cannot be read counts against the address" do
    {
      "no body" => {},
      "no user" => { params: { email: "ana@example.com", password: "password" } },
      "a user that is not a hash" => { params: { user: "ana@example.com" } },
      "a list of users" => { params: { user: [ { email: "ana@example.com" } ] } },
      "no email" => { params: { user: { password: "password" } } },
      "a blank email" => { params: { user: { email: " " } } },
      "a list of emails" => { params: { user: { email: [ "ana@example.com" ] } } },
      "a hash of emails" => { params: { user: { email: { a: "ana@example.com" } } } },
      "conflicting params" => { input: "user=1&user[email]=ana@example.com" },
      "a bad escape" => { input: "user[email]=%" },
      "bad encoding" => { input: "user[email]=%FF" },
      "params too deep" => { input: "user#{"[a]" * 200}=1" },
      "a bad escape in the query" => { query: "user%5Bemail%5D=%25%" },
      "a file" => { input: %(--x\r\nContent-Disposition: form-data; name="user[email]"; filename="a"\r\n\r\na\r\n--x--\r\n), **MULTIPART_BODY },
      "a truncated form" => { input: %(--x\r\nContent-Disposition: form-data; name="user[email]"\r\n\r\na), **MULTIPART_BODY },
      "malformed JSON" => { input: "{", **JSON_BODY },
      "a JSON list" => { input: "[1]", **JSON_BODY },
      "a JSON number" => { input: "1", **JSON_BODY },
      "a JSON email that is a number" => { input: { user: { email: 1 } }.to_json, **JSON_BODY },
      "a JSON email that is a list" => { input: { user: { email: [ "ana@example.com" ] } }.to_json, **JSON_BODY },
      "bad encoding in JSON" => { input: %({"user":{"email":"\xFF"}}).b, **JSON_BODY },
      "a bad content type" => { input: "user[email]=ana@example.com", "CONTENT_TYPE" => "not a type" }
    }.each do |case_name, request|
      Rack::Attack.cache.store.clear

      40.times { assert_nil sign_in_refused_by(**request), case_name }
      assert_equal "logins/ip", sign_in_refused_by(**request), case_name
    end
  end

  # The one Rails gives the controller, and so Devise.
  test "a second email elsewhere in the request does not hide the one that counts" do
    real = { user: { email: "ana@example.com" } }
    multipart = %(--x\r\nContent-Disposition: form-data; name="user[email]"\r\n\r\nana@example.com\r\n--x--\r\n)

    {
      "the query rather than the form" => ->(decoy) { { query: real.to_query, input: decoy.to_query, **FORM_BODY } },
      "the query rather than the JSON" => ->(decoy) { { query: real.to_query, input: decoy.to_json, **JSON_BODY } },
      "the last in the form" => ->(decoy) { { input: "#{decoy.to_query}&#{real.to_query}", **FORM_BODY } },
      "the JSON" => ->(_decoy) { { input: real.to_json, **JSON_BODY } },
      "the multipart form" => ->(_decoy) { { input: multipart, **MULTIPART_BODY } }
    }.each do |case_name, request|
      Rack::Attack.cache.store.clear

      10.times { |i| assert_nil sign_in_refused_by(**request.call({ user: { email: "decoy#{i}@example.com" } })), case_name }
      assert_equal "logins/ip_and_email", sign_in_refused_by(**request.call({ user: { email: "decoy@example.com" } })), case_name
    end
  end

  test "every path that reaches the sign-in is limited" do
    %w[
      /users/sign_in/ //users/sign_in /users//sign_in /users/sign_in.json /users/sign_in.json/
      /users/sign_in.turbo_stream /users/sign_in.a-b /users/sign_in.%6A
    ].each do |path|
      Rack::Attack.cache.store.clear

      10.times { assert_nil sign_in_refused_by(path, email: "ana@example.com"), path }
      assert_equal "logins/ip_and_email", sign_in_refused_by(path, email: "ana@example.com"), path
    end
  end

  test "other paths are not limited" do
    %w[ /users /users/sign_in_help /users/sign_in/help /en/users/sign_in ].each do |path|
      41.times { assert_nil sign_in_refused_by(path, email: "ana@example.com"), path }
    end
  end

  test "the app still gets the sign-in form" do
    env = env_for("/users/sign_in", method: "POST", params: { user: { email: "ana@example.com" } })
    app = ->(app_env) { [ 200, {}, [ ActionDispatch::Request.new(app_env).params.dig(:user, :email) ] ] }

    assert_equal [ "ana@example.com" ], Rack::Attack.new(app).call(env).last
  end

  test "emails are kept out of the cache" do
    keys = []
    count = ->(event) { keys << event.payload[:key] }
    ActiveSupport::Notifications.subscribed(count, "cache_increment.active_support") do
      sign_in_refused_by(email: "ana@example.com")
    end

    assert_equal 2, keys.size
    assert_empty keys.grep(/ana|example/)
    assert_match "logins/ip_and_email:203.0.113.5/#{Digest::SHA256.hexdigest("ana@example.com")}", keys.last
  end

  test "custom path, limits and period" do
    Rack::Attack.clear_configuration
    RobotBouncer::Rules.limit_sign_ins path: "/admin.area/sign_in", per_address: 3, per_address_and_email: 1, period: 1.minute

    assert_nil sign_in_refused_by("/admin.area/sign_in", email: "ana@example.com")
    assert_equal "logins/ip_and_email", sign_in_refused_by("/admin.area/sign_in", email: "ana@example.com")
    assert_nil sign_in_refused_by("/admin.area/sign_in", email: "rui@example.com")
    assert_equal "logins/ip", sign_in_refused_by("/admin.area/sign_in", email: "eva@example.com")

    5.times { assert_nil sign_in_refused_by("/users/sign_in", email: "ana@example.com") }
    5.times { assert_nil sign_in_refused_by("/admin-area/sign_in", email: "ana@example.com") }

    travel 1.minute
    assert_nil sign_in_refused_by("/admin.area/sign_in", email: "ana@example.com")
  end

  private
    def sign_in_refused_by(path = "/users/sign_in", email: nil, method: "POST", **request)
      request[:params] = { user: { email: email, password: "password" } } if email

      refused_by(path, method: method, **request)
    end
end
