module RobotBouncer
  class BotCheck
    class << self
      # Signed so a bot can't backdate it to pass the fill-time check.
      def started_at_token
        verifier.generate(Time.current.to_f)
      end

      def started_at_from(token)
        verifier.verified(token.to_s)
      end

      private
        def verifier
          Rails.application.message_verifier(RobotBouncer.verifier_name)
        end
    end

    def initialize(website:, started_at:, started_at_copy:)
      @website = website
      @token = started_at
      @token_copy = started_at_copy
      @started_at = self.class.started_at_from(started_at)
    end

    # Bots fill the hidden honeypot field, post the form faster than a person could type into it, or
    # never run the JavaScript that copies the start time, if the app requires it.
    def failure
      if @website.present?
        :honeypot
      elsif @started_at.nil?
        :missing_start
      elsif Time.current.to_f - @started_at < RobotBouncer.minimum_fill_time
        :too_fast
      elsif RobotBouncer.require_script && @token_copy != @token
        :no_script
      end
    end

    # Carried over to a re-rendered form, so correcting it isn't timed from zero again.
    def started_at_token
      @started_at ? @token : self.class.started_at_token
    end
  end
end
