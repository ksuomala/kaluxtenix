class Api::V1::WorkoutsController < Api::V1::DocumentsController
  self.write_scope = "workouts:write"

  START_FIELDS = %w[ id planned_workout_id started_at ].freeze

  def index
    limit = limit_param(default: 20)
    workouts = records.kept.order(started_at: :desc, id: :desc)
    workouts = workouts.where(started_at: time_param(:from)..) if params[:from].present?
    workouts = workouts.where(started_at: ...time_param(:before)) if params[:before].present?
    page = workouts.limit(limit + 1).to_a

    render json: {
      data: ApiSerializer.render_all(page.first(limit)),
      next_before: (page[limit - 1].started_at.utc.iso8601(6) if page.size > limit)
    }
  end

  def start
    created = false
    workout = write do
      records.find_by(id: start_params[:id]) || begin
        created = true
        planned = PlannedWorkout.kept.where(program: Program.where(user: current_user)).find(start_params[:planned_workout_id])
        planned.start_workout!(**start_params.except(:planned_workout_id).compact)
      end
    end
    raise Gone if workout.deleted?

    render_record workout, status: created ? :created : :ok
  end

  private
    def model = Workout

    def start_params
      @start_params ||= begin
        unknown = document.keys - START_FIELDS
        raise BadParameter, "Unknown fields: #{unknown.join(", ")}." if unknown.any?

        id, planned_workout_id = document.values_at("id", "planned_workout_id").map { |value| uuid(value) }
        raise BadParameter, "planned_workout_id is required." unless planned_workout_id

        { id:, planned_workout_id:, started_at: document["started_at"] && Time.iso8601(document["started_at"].to_s) }
      rescue ArgumentError
        raise BadParameter, "started_at must be an ISO 8601 time."
      end
    end

    def uuid(value)
      return value if value.nil? || value.to_s.match?(ApplicationRecord::UUID_FORMAT)

      raise BadParameter, "id and planned_workout_id must be UUIDs."
    end
end
