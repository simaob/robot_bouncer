require "test_helper"

class RobotBouncer::BotCheckTest < ActiveSupport::TestCase
  include BouncerSettings, RobotBouncer::TestHelper

  setup { freeze_time }

  test "a form filled at a person's pace passes" do
    assert_nil failure(started_at: signed_started_at(RobotBouncer.minimum_fill_time.ago))
  end

  test "a filled hidden field fails" do
    assert_equal :honeypot, failure(website: "https://example.com")
  end

  test "a form sent back in under the minimum time fails" do
    assert_equal :too_fast, failure(started_at: signed_started_at((RobotBouncer.minimum_fill_time - 1.second).ago))
  end

  test "a fraction of a second short of the minimum time fails" do
    travel_to Time.zone.parse("2025-06-15 10:00:48.85"), with_usec: true
    token = RobotBouncer::BotCheck.started_at_token

    travel_to Time.zone.parse("2025-06-15 10:00:51.05"), with_usec: true
    assert_equal :too_fast, failure(started_at: token)

    travel_to Time.zone.parse("2025-06-15 10:00:51.90"), with_usec: true
    assert_nil failure(started_at: token)
  end

  test "a start time signed in whole seconds counts" do
    verifier = Rails.application.message_verifier(:bot_check_started_at)

    assert_nil failure(started_at: verifier.generate(1.minute.ago.to_i))
    assert_equal :too_fast, failure(started_at: verifier.generate(1.second.ago.to_i))
  end

  test "a start time the browser did not copy fails" do
    token = signed_started_at

    [ nil, "", signed_started_at(2.minutes.ago), [ token ], { "x" => token }, ActionController::Parameters.new(x: token) ].each do |copy|
      assert_equal :no_script, failure(started_at: token, started_at_copy: copy), "expected #{copy.inspect} to fail"
    end
  end

  test "the other failures are reported ahead of a start time that was not copied" do
    assert_equal :honeypot, failure(website: "https://example.com", started_at_copy: nil)
    assert_equal :missing_start, failure(started_at: nil, started_at_copy: nil)
    assert_equal :too_fast, failure(started_at: signed_started_at(1.second.ago), started_at_copy: nil)
  end

  test "without requiring JavaScript, the copy doesn't matter" do
    RobotBouncer.require_script = false

    [ nil, "", "forged", signed_started_at ].each { |copy| assert_nil failure(started_at_copy: copy), copy.inspect }
  end

  test "without requiring JavaScript, the other checks stay" do
    RobotBouncer.require_script = false

    assert_equal :honeypot, failure(website: "https://example.com", started_at_copy: nil)
    assert_equal :missing_start, failure(started_at: nil)
    assert_equal :missing_start, failure(started_at: "forged")
    assert_equal :too_fast, failure(started_at: signed_started_at(1.second.ago), started_at_copy: nil)
  end

  test "a missing, unsigned or tampered start time fails" do
    other_purpose = Rails.application.message_verifier(:something_else).generate(1.minute.ago.to_i)

    [ nil, "", 1.hour.ago.to_i.to_s, "#{signed_started_at}0", other_purpose, [ signed_started_at ] ].each do |token|
      assert_equal :missing_start, failure(started_at: token), "expected #{token.inspect} to fail"
    end
  end

  test "a valid start time is carried over to the form shown again" do
    token = signed_started_at(1.second.ago)

    assert_equal token, RobotBouncer::BotCheck.new(website: nil, started_at: token, started_at_copy: nil).started_at_token
  end

  test "a forged start time is replaced with one that starts now" do
    token = RobotBouncer::BotCheck.new(website: nil, started_at: "forged", started_at_copy: nil).started_at_token

    assert_equal :too_fast, failure(started_at: token)
    travel RobotBouncer.minimum_fill_time
    assert_nil failure(started_at: token)
  end

  test "the default settings" do
    assert_equal 3.seconds, RobotBouncer.minimum_fill_time
    assert_equal :bot_check_started_at, RobotBouncer.verifier_name
    assert_equal true, RobotBouncer.require_script
  end

  test "a custom minimum time" do
    RobotBouncer.minimum_fill_time = 10.seconds
    assert_equal :too_fast, failure(started_at: signed_started_at(9.seconds.ago))
    assert_nil failure(started_at: signed_started_at(10.seconds.ago))

    RobotBouncer.minimum_fill_time = 0
    assert_nil failure(started_at: signed_started_at(Time.current))
  end

  test "the minimum time is a number or a duration" do
    [ 0, 3, 2.5, 3.seconds, 1.minute ].each do |time|
      RobotBouncer.minimum_fill_time = time
      assert_equal time, RobotBouncer.minimum_fill_time
    end

    [ nil, "3", "", :fast, [ 3 ], 1..3 ].each do |time|
      error = assert_raises(ArgumentError, time.inspect) { RobotBouncer.minimum_fill_time = time }
      assert_equal "RobotBouncer.minimum_fill_time must be a number of seconds or a duration, not #{time.inspect}", error.message
    end
    assert_equal 1.minute, RobotBouncer.minimum_fill_time
  end

  test "a custom verifier name signs and checks the start time" do
    old_token = signed_started_at
    RobotBouncer.verifier_name = :message_started_at
    token = Rails.application.message_verifier(:message_started_at).generate(1.minute.ago.to_f)

    assert_nil failure(started_at: token)
    assert_equal token, signed_started_at
    assert_equal :missing_start, failure(started_at: old_token)
    assert_equal :too_fast, failure(started_at: RobotBouncer::BotCheck.started_at_token)
  end

  test "the test helper's params pass" do
    assert_nil failure(**bot_check_params)
    assert_equal :too_fast, failure(**bot_check_params(started_at: signed_started_at(1.second.ago)))
  end

  private
    def failure(website: "", started_at: signed_started_at, started_at_copy: started_at)
      RobotBouncer::BotCheck.new(website: website, started_at: started_at, started_at_copy: started_at_copy).failure
    end
end
