# The README's example, showing the failure to the tests.
class MessagesController < ApplicationController
  def new
    @message = Message.new
    @started_at_token = RobotBouncer::BotCheck.started_at_token
  end

  def create
    @message = Message.new(message_params)

    if @failure = bot_check.failure
      show_form_again
    elsif @message.save
      redirect_to root_url, notice: "Message sent"
    else
      show_form_again
    end
  end

  private
    def bot_check
      # Read as they come: a missing or malformed field is the check's to refuse.
      @bot_check ||= begin
        fields = params.expect(message: {})
        RobotBouncer::BotCheck.new(website: fields[:website], started_at: fields[:started_at],
          started_at_copy: fields[:started_at_copy])
      end
    end

    # Keeps the time the form was first opened, so that a quick correction isn't refused.
    def show_form_again
      @started_at_token = bot_check.started_at_token
      render :new, status: :unprocessable_content
    end

    def message_params
      params.expect(message: [ :name ])
    end
end
