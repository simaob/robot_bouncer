require "rails"
require "active_support/core_ext/numeric/time"
require "rack/attack"

require "robot_bouncer/version"
require "robot_bouncer/engine"
require "robot_bouncer/sign_in_attempt"
require "robot_bouncer/rules"
require "robot_bouncer/bot_check"

module RobotBouncer
  class MissingSupportEmail < StandardError; end

  @minimum_fill_time = 3.seconds
  @verifier_name = :bot_check_started_at
  @require_script = true

  class << self
    attr_reader :minimum_fill_time
    attr_accessor :verifier_name, :require_script
    attr_writer :support_email

    def minimum_fill_time=(time)
      if time.is_a?(Numeric) # Durations say they are too.
        @minimum_fill_time = time
      else
        raise ArgumentError, "RobotBouncer.minimum_fill_time must be a number of seconds or a duration, not #{time.inspect}"
      end
    end

    def support_email
      @support_email.presence || raise(MissingSupportEmail,
        "The bot check needs an email address to show to people without JavaScript. " \
        "Set RobotBouncer.support_email in config/initializers/robot_bouncer.rb")
    end
  end
end
