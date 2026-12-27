class Api::V1::BaseController < ActionController::API
  include ActionController::HttpAuthentication::Token::ControllerMethods

  class BadParameter < StandardError; end
  class Gone < StandardError; end

  wrap_parameters false

  class_attribute :write_scope

  before_action :authenticate
  before_action :require_scope

  rescue_from DocumentWriter::Invalid do |error|
    render_error :unprocessable_content, error.message, details: error.details
  end
  rescue_from ActiveModel::RangeError do
    render_error :unprocessable_content, "A number is too large."
  end
  rescue_from ActiveRecord::RecordNotFound do
    render_error :not_found, "Not found."
  end
  rescue_from Gone do
    render_error :gone, "This record has been deleted."
  end
  rescue_from ActiveRecord::RecordNotUnique do
    render_error :conflict, "An id in this request is already in use."
  end
  rescue_from BadParameter, ActionDispatch::Http::Parameters::ParseError do |error|
    render_error :bad_request, error.is_a?(BadParameter) ? error.message : "The body is not valid JSON."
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

    def require_scope
      scope = request.get? || request.head? ? "read" : write_scope
      render_error :forbidden, "This token lacks the #{scope} scope." unless current_token.allows?(scope)
    end

    # One write at a time per user: otherwise a slow write could commit behind a sync cursor and never be synced.
    def write(&)
      current_user.with_lock(&)
    end

    def document
      request.request_parameters.to_h
    end

    def write_document(record, attributes = document)
      DocumentWriter.new(current_user).write!(record, attributes)
    end

    def render_record(record, status: :ok)
      render json: ApiSerializer.render_all([ record.class.find(record.id) ]).first, status:
    end

    def render_error(status, message, **extra)
      render json: { error: { code: status, message:, **extra } }, status:
    end

    def date_param(name, default: nil)
      params[name].present? ? Date.iso8601(params[name]) : default
    rescue Date::Error
      raise BadParameter, "#{name} must be a date like 2027-01-31."
    end

    def time_param(name)
      Time.iso8601(params[name]) if params[name].present?
    rescue ArgumentError
      raise BadParameter, "#{name} must be an ISO 8601 time."
    end

    def limit_param(default:, max: 100)
      Integer(params.fetch(:limit, default), exception: false)&.clamp(1, max) or raise BadParameter, "limit must be a whole number."
    end
end
