module RobotBouncer
  # For apps' own tests: require "robot_bouncer/test_helper" and include it.
  module TestHelper
    # Signs the time a form was opened directly, because BotCheck only issues tokens for now and travel_to
    # blocks can't be nested.
    def signed_started_at(at = 1.minute.ago)
      Rails.application.message_verifier(RobotBouncer.verifier_name).generate(at.to_f)
    end

    # What the form sends once the browser has run the bot-check controller.
    def bot_check_params(started_at: signed_started_at)
      { started_at: started_at, started_at_copy: started_at }
    end
  end
end
