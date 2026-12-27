module ApiSerializer
  PRELOADS = {
    "Program" => { planned_workouts: { planned_sets: :exercise } },
    "PlannedWorkout" => { planned_sets: :exercise },
    "Workout" => { workout_sets: :exercise }
  }.freeze

  module_function

  def render_all(records)
    records.group_by { |record| record.class.name }.each do |name, group|
      ActiveRecord::Associations::Preloader.new(records: group, associations: PRELOADS[name]).call if PRELOADS[name]
    end
    records.map { |record| render(record) }
  end

  def render(record)
    public_send(record.class.name.underscore, record)
  end

  def user(user)
    { id: user.id, email_address: user.email_address, time_zone: user.time_zone }
  end

  def exercise(exercise)
    exercise.slice(:id, :name, :tracking_type, :primary_muscle, :secondary_muscles, :equipment, :notes)
      .merge(updated_at: time(exercise.updated_at))
  end

  def program_summary(program)
    program.slice(:id, :name, :notes, :active, :starts_on).merge(updated_at: time(program.updated_at))
  end

  def program(program)
    program_summary(program).merge(workouts: program.planned_workouts.map { |workout| planned_workout(workout) })
  end

  def planned_workout(workout)
    workout.slice(:id, :program_id, :name, :week, :day, :notes)
      .merge(updated_at: time(workout.updated_at), sets: workout.planned_sets.map { |set| planned_set(set) })
  end

  def planned_set(set)
    set.slice(:id, :exercise_id, :set_type, :superset_group, :target_reps_min, :target_reps_max, :target_seconds, :rest_seconds)
      .merge(exercise_name: set.exercise.name, target_load_kg: number(set.target_load_kg), target_rpe: number(set.target_rpe))
  end

  def workout(workout)
    workout.slice(:id, :planned_workout_id, :name, :notes).merge(
      started_at: time(workout.started_at), finished_at: time(workout.finished_at), updated_at: time(workout.updated_at),
      sets: workout.workout_sets.map { |set| workout_set(set) }
    )
  end

  def workout_set(set)
    planned_set(set).merge(
      reps: set.reps, seconds: set.seconds, load_kg: number(set.load_kg), rpe: number(set.rpe), completed_at: time(set.completed_at)
    )
  end

  def body_weight(body_weight)
    { id: body_weight.id, date: body_weight.measured_on, weight_kg: number(body_weight.weight_kg), updated_at: time(body_weight.updated_at) }
  end

  def number(value)
    value&.to_f&.round(2)
  end

  def time(value)
    value&.utc&.iso8601(3)
  end
end
