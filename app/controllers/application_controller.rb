class ApplicationController < ActionController::Base
  include Authentication
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes

  around_action :use_time_zone

  rescue_from DocumentWriter::Invalid do |error|
    render json: { error: { message: error.message, details: error.details } }, status: :unprocessable_content
  end

  private
    def use_time_zone(&)
      Time.use_zone(Current.user&.time_zone, &)
    end

    # The sync feed relies on one write at a time per user, as in Api::V1::BaseController.
    def write(&)
      Current.user.with_lock(&)
    end

    def write_document(record, attributes)
      DocumentWriter.new(Current.user).write!(record, attributes.to_h)
    end
end
