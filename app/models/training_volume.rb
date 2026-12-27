class TrainingVolume
  Muscle = Struct.new(:name, :sets, :secondary_sets, :volume_kg)

  UNSPECIFIED = "unspecified"

  def initialize(user, from:, to:)
    @user, @from, @to = user, from, to
    @body_weights = BodyWeightTimeline.new(user)
  end

  def weeks
    totals = (@from.beginning_of_week..@to).step(7).to_h { |week| [ week, {} ] }

    counted_sets.each do |set|
      date = @user.local_date(set.workout.started_at)
      week = totals.fetch(date.beginning_of_week)

      primary = muscle(week, set.exercise.primary_muscle || UNSPECIFIED)
      primary.sets += 1
      primary.volume_kg += set.volume_kg(@body_weights.on(date)) || 0
      set.exercise.secondary_muscles.each { |name| muscle(week, name).secondary_sets += 1 }
    end

    totals.transform_values { |muscles| muscles.values.sort_by(&:name) }
  end

  private
    def counted_sets
      zone = ActiveSupport::TimeZone[@user.time_zone]
      period = zone.local(@from.year, @from.month, @from.day)...(zone.local(@to.year, @to.month, @to.day) + 1.day)

      WorkoutSet.completed.merge(@user.workouts.where(started_at: period))
        .includes(:exercise, :workout).select(&:counts_towards_stats?)
    end

    def muscle(week, name)
      week[name] ||= Muscle.new(name, 0, 0, 0)
    end
end
