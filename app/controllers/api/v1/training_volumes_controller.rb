class Api::V1::TrainingVolumesController < Api::V1::BaseController
  MAX_WEEKS = 104

  def show
    to = date_param(:to, default: current_user.local_date)
    from = date_param(:from, default: to - 3.weeks).beginning_of_week
    raise BadParameter, "from must not be after to." if from > to
    raise BadParameter, "The period can be at most #{MAX_WEEKS} weeks." if to - from > MAX_WEEKS * 7

    weeks = TrainingVolume.new(current_user, from:, to:).weeks
    render json: { data: weeks.map { |week_start, muscles|
      { week_start:, muscles: muscles.map { |muscle| muscle.to_h.merge(volume_kg: ApiSerializer.number(muscle.volume_kg)) } }
    } }
  end
end
