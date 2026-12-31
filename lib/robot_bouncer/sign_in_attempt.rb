module RobotBouncer
  class SignInAttempt # :nodoc:
    def initialize(request, path:)
      @request = request
      @path = path
    end

    # A format suffix, known or not, reaches the same action.
    def made?
      @request.post? && @request.path.match?(%r{\A#{Regexp.escape(@path)}(\.[^/]+)?\z})
    end

    # Read and normalised as Devise does. A body Rails can't parse never reaches Devise.
    def email
      credentials = ActionDispatch::Request.new(@request.env).params[:user]
      email = credentials[:email] if credentials.is_a?(Hash)

      email.downcase.strip.presence if email.is_a?(String)
    rescue ActionController::BadRequest, ActionDispatch::Http::Parameters::ParseError, ActionDispatch::Http::MimeNegotiation::InvalidType
      nil
    end
  end
end
