class Api::V1::ExercisesController < Api::V1::DocumentsController
  self.write_scope = "exercises:write"

  def index
    render json: { data: ApiSerializer.render_all(records.kept.order(:name).to_a) }
  end

  def history
    sessions = ExerciseHistory.new(existing_record).sessions(limit: limit_param(default: 5), before: time_param(:before))

    render json: { data: sessions.map { |session|
      {
        workout_id: session.workout.id,
        workout_name: session.workout.name,
        started_at: ApiSerializer.time(session.workout.started_at),
        volume_kg: ApiSerializer.number(session.volume_kg),
        best_estimated_one_rep_max_kg: ApiSerializer.number(session.best_estimated_one_rep_max_kg),
        sets: session.sets.map { |set| ApiSerializer.workout_set(set) }
      }
    } }
  end

  def records_summary
    records = ExerciseHistory.new(existing_record).records

    render json: records.transform_values { |record|
      record && {
        value: ApiSerializer.number(record.value),
        workout_id: record.workout.id,
        achieved_at: ApiSerializer.time(record.workout.started_at),
        set: record.set && ApiSerializer.workout_set(record.set)
      }
    }
  end

  private
    def model = Exercise
end
