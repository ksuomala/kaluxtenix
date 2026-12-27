class Api::V1::ChangesController < Api::V1::BaseController
  def index
    feed = ChangeFeed.new(current_user, cursor: params[:cursor])
    documents = ApiSerializer.render_all(feed.records.reject(&:deleted?)).index_by { |document| document["id"] || document[:id] }

    render json: {
      changes: feed.records.map { |record|
        { type: record.class.name.underscore, id: record.id, deleted: record.deleted?, data: documents[record.id] }
      },
      cursor: feed.cursor,
      has_more: feed.more?
    }
  rescue ChangeFeed::InvalidCursor
    raise BadParameter, "cursor is not valid. Leave it out to start a full sync."
  end
end
