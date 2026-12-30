class Api::V1::BodyWeightsController < Api::V1::BaseController
  self.write_scope = "body_weights:write"

  def index
    to = date_param(:to, default: current_user.local_date)
    from = date_param(:from, default: to - 89)
    trend = BodyWeightTrend.new(current_user, from:, to:)

    render json: {
      data: trend.entries.map { |entry| ApiSerializer.body_weight(entry.record).merge(average_kg: ApiSerializer.number(entry.average_kg)) },
      average_kg: ApiSerializer.number(trend.average_kg),
      weekly_change_kg: ApiSerializer.number(trend.weekly_change_kg)
    }
  end

  def update
    created = false
    body_weight = write do
      record = BodyWeight.entry_for(current_user, date)
      created = record.new_record? || record.deleted_at_changed?
      write_document(record)
    end
    render_record body_weight, status: created ? :created : :ok
  end

  def destroy
    write { BodyWeight.on(current_user, date).first!.soft_delete! }
    head :no_content
  end

  private
    def date
      date_param(:date)
    end
end
