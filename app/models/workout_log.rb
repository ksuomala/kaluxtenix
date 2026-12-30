class WorkoutLog
  attr_reader :workout

  def initialize(workout, exercises: workout.workout_sets.map(&:exercise).uniq)
    @workout = workout
    @exercises = exercises
    @previous = PreviousSets.new(workout, exercise_ids: exercises.map(&:id))
  end

  def blocks
    @blocks ||= SetBlocks.new(workout.workout_sets).to_a
  end

  def sets
    @sets ||= blocks.flat_map(&:sets)
  end

  def finished_sets
    sets.select(&:completed_at)
  end

  def last_time(set)
    @previous.for(set)
  end

  def current_set
    return if workout.finished_at?

    latest = finished_sets.max_by(&:completed_at)
    (latest ? sets.rotate(sets.index(latest) + 1) : sets).find { |set| set.completed_at.nil? }
  end

  def load_kg(set)
    return set.load_kg if set.completed_at? || set.load_kg

    set.target_load_kg || last_time(set)&.load_kg
  end

  def amount(set)
    if set.exercise.hold?
      set.seconds || last_time(set)&.seconds || set.target_seconds
    else
      set.reps || last_time(set)&.reps || set.target_reps_min || set.target_reps_max
    end
  end

  def as_json(*)
    workout.slice(:id, :planned_workout_id, :notes).merge(
      version: workout.cache_version,
      started_at: ApiSerializer.time(workout.started_at), finished_at: ApiSerializer.time(workout.finished_at),
      sets: workout.workout_sets.map { |set| ApiSerializer.workout_set(set).except(:exercise_name) },
      exercises: exercises_as_json
    )
  end

  def exercises_as_json
    @exercises.to_h do |exercise|
      previous = { warmup: true, other: false }.transform_values do |warmup|
        @previous.of(exercise.id, warmup:).map { |set| ApiSerializer.workout_set(set).slice(:load_kg, :reps, :seconds) }
      end
      [ exercise.id, exercise.slice(:name, :tracking_type, :notes).merge(previous:) ]
    end
  end
end
