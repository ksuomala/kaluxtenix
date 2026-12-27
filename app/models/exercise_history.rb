class ExerciseHistory
  Session = Data.define(:workout, :sets, :volume_kg, :best_estimated_one_rep_max_kg)
  Record = Data.define(:value, :workout, :set)

  def initialize(exercise)
    @exercise = exercise
    @user = exercise.user
    @body_weights = BodyWeightTimeline.new(@user)
  end

  def sessions(limit:, before: nil)
    workouts = Workout.where(id: completed_sets.select(:workout_id)).order(started_at: :desc).limit(limit)
    workouts = workouts.where(started_at: ...before) if before

    build_sessions(workouts.to_a)
  end

  def records
    sessions = build_sessions(Workout.where(id: completed_sets.select(:workout_id)).order(:started_at).to_a)
    sets = sessions.flat_map { |session| session.sets.select(&:counts_towards_stats?) }

    {
      heaviest_load_kg: best_set(sets, &:load_kg),
      estimated_one_rep_max_kg: best_set(sets) { |set| set.estimated_one_rep_max_kg(body_weight_for(set.workout)) },
      most_reps: best_set(sets, &:reps),
      longest_hold_seconds: (best_set(sets, &:seconds) if @exercise.hold?),
      highest_session_volume_kg: best_session(sessions)
    }
  end

  private
    def completed_sets
      WorkoutSet.completed.where(exercise: @exercise)
    end

    def build_sessions(workouts)
      sets_by_workout = completed_sets.where(workout: workouts).order(:position).group_by(&:workout_id)

      workouts.map do |workout|
        sets = sets_by_workout.fetch(workout.id).each { |set| set.association(:workout).target = workout; set.association(:exercise).target = @exercise }
        body_weight = body_weight_for(workout)
        counted = sets.select(&:counts_towards_stats?)

        Session.new(
          workout:, sets:,
          volume_kg: counted.filter_map { |set| set.volume_kg(body_weight) }.sum.nonzero?,
          best_estimated_one_rep_max_kg: counted.filter_map { |set| set.estimated_one_rep_max_kg(body_weight) }.max
        )
      end
    end

    def best_set(sets)
      set, value = sets.map { |set| [ set, yield(set) ] }.reject { |_, value| value.nil? }.max_by(&:last)
      Record.new(value:, workout: set.workout, set:) if set
    end

    def best_session(sessions)
      session = sessions.select(&:volume_kg).max_by(&:volume_kg)
      Record.new(value: session.volume_kg, workout: session.workout, set: nil) if session
    end

    def body_weight_for(workout)
      @body_weights.on(@user.local_date(workout.started_at))
    end
end
