class ChangeFeed
  class InvalidCursor < StandardError; end

  MODELS = [ Exercise, Program, Workout, BodyWeight ].freeze
  PAGE_SIZE = 200

  attr_reader :records, :cursor

  def initialize(user, cursor: nil, page_size: PAGE_SIZE)
    @user = user
    @position = decode(cursor) if cursor.present?

    found = MODELS.flat_map { |model| changed(model).limit(page_size + 1).to_a }.sort_by { |record| position_of(record) }
    @records = found.first(page_size)
    @more = found.size > page_size
    @cursor = @records.any? ? encode(@records.last) : cursor.presence
  end

  def more?
    @more
  end

  private
    def changed(model)
      records = model.where(user: @user).order(:updated_at, :id)
      @position ? records.where("(updated_at, id) > (?, ?)", *@position) : records
    end

    def position_of(record)
      [ record.updated_at, record.id ]
    end

    def encode(record)
      Base64.urlsafe_encode64("#{record.updated_at.utc.iso8601(6)}|#{record.id}", padding: false)
    end

    def decode(cursor)
      time, id = Base64.urlsafe_decode64(cursor).split("|")
      raise InvalidCursor unless id&.match?(ApplicationRecord::UUID_FORMAT)

      [ Time.iso8601(time), id ]
    rescue ArgumentError
      raise InvalidCursor
    end
end
