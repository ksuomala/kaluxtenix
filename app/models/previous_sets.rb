class PreviousSets
  def initialize(workout, exercise_ids: workout.workout_sets.map(&:exercise_id).uniq)
    @workout = workout
    @exercise_ids = exercise_ids
  end

  def for(set)
    matches[set]
  end

  def of(exercise_id, warmup: false)
    previous.fetch([ exercise_id, warmup ], [])
  end

  private
    def matches
      @matches ||= by_exercise_and_kind(@workout.workout_sets)
        .flat_map { |(exercise_id, warmup), sets| sets.zip(of(exercise_id, warmup:)) }.to_h
    end

    def previous
      @previous ||= by_exercise_and_kind(
        completed_sets.where("(workout_sets.exercise_id, workout_sets.workout_id) IN (?)", latest_workouts)
          .includes(:exercise).order(:position)
      )
    end

    def latest_workouts
      completed_sets.select("DISTINCT ON (workout_sets.exercise_id) workout_sets.exercise_id, workout_sets.workout_id")
        .order("workout_sets.exercise_id, workouts.started_at DESC, workouts.id")
    end

    def completed_sets
      WorkoutSet.completed.where(
        exercise_id: @exercise_ids, workouts: { user_id: @workout.user_id, started_at: ...@workout.started_at }
      )
    end

    def by_exercise_and_kind(sets)
      sets.group_by { |set| [ set.exercise_id, set.warmup_set? ] }
    end
end
