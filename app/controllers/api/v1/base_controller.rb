class Api::V1::BaseController < ActionController::API
  include ActionController::HttpAuthentication::Token::ControllerMethods

  before_action :authenticate

  class << self
    def requires_scope(scope, **options)
      before_action(**options) { require_scope(scope) }
    end
  end

  private
    attr_reader :current_token

    def current_user
      current_token.user
    end

    def authenticate
      @current_token = authenticate_with_http_token { |plaintext, _| ApiToken.authenticate(plaintext) }

      if current_token
        current_token.record_use!
      else
        response.set_header("WWW-Authenticate", "Bearer")
        render_error :unauthorized, "Missing, invalid or revoked API token."
      end
    end

    def require_scope(scope)
      render_error :forbidden, "This token lacks the #{scope} scope." unless current_token.allows?(scope)
    end

    def render_error(status, message)
      render json: { error: { code: status, message: } }, status:
    end
end
