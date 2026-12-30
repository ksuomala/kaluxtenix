module ProgramsHelper
  SET_TYPE_NAMES = { "working" => "Working sets", "warmup" => "Warm-up", "drop" => "Drop sets", "failure" => "To failure" }.freeze

  def weekday(day)
    t("date.day_names")[day % 7]
  end

  def short_weekday(day)
    t("date.abbr_day_names")[day % 7]
  end

  def program_period(program)
    [ pluralize(program.week_count, "week"), ("from #{l program.starts_on, format: :day_and_year}" if program.starts_on) ].compact.join(" ")
  end

  def date_of(program, week, day = 1)
    PlannedWorkout.new(program:, week:, day:).scheduled_on
  end

  def day_text(program, week, day)
    date = date_of(program, week, day) if week && day
    [ ("Week #{week}" if week), (date ? l(date, format: :day) : (weekday(day) if day)) ].compact.join(", ").presence || "No day"
  end

  def workout_state(planned_workout)
    return if planned_workout.latest_workout.nil?

    planned_workout.done? ? "done" : "in progress"
  end

  def main_lifts(planned_workout)
    planned_workout.planned_sets.group_by(&:exercise).first(2).map { |exercise, sets| [ exercise.name, lift_figure(exercise, sets) ] }
  end

  def occupied_days(planned_workout)
    later = planned_workout.later_weeks
    others = planned_workout.program.planned_workouts.select { |other| other != planned_workout && other.workouts.empty? && other.week && other.day }

    others.each_with_object(Hash.new { |days, key| days[key] = [] }) { |other, days|
      days["#{other.week}-#{other.day}"] |= [ other.name ]
      days["later-#{other.day}"] |= [ other.name ] if later.cover?(other.week)
    }.transform_values(&:to_sentence)
  end

  def set_lines(sets)
    sets.chunk_while { |set, following| set.repeats?(following) }
  end

  def set_documents(sets)
    sets.map { |set| ApiSerializer.planned_set(set).except(:exercise_name) }.to_json
  end

  def version_of(record)
    record.updated_at&.iso8601(6)
  end

  def plan_icon(path)
    tag.svg(tag.path(d: path), class: "icon", width: 18, height: 18, viewBox: "0 0 24 24", aria: { hidden: true })
  end

  def latest_results(planned_workout)
    exercise_ids = planned_workout.planned_sets.map(&:exercise_id).uniq

    if planned_workout.done?
      sets = planned_workout.latest_workout.workout_sets.includes(:exercise).select(&:completed_at).reject(&:warmup_set?)
      sets.group_by(&:exercise_id).transform_values { |own| "Done #{results_text(own)}" }
    else
      previous = PreviousSets.new(Workout.new(user: Current.user, started_at: Time.current), exercise_ids:)
      exercise_ids.index_with { |id| "Last time #{results_text(previous.of(id))}" if previous.of(id).any? }
    end
  end

  def results_text(sets)
    sets.chunk_while { |set, following| set.load_kg == following.load_kg }.map { |run|
      exercise, load = run.first.exercise, run.first.load_kg
      amounts = run.map { |set| exercise.hold? ? set.seconds : set.reps }.join(", ")

      [ (load_text(load, exercise) unless exercise.hold? && !load&.nonzero?), exercise.hold? ? "#{amounts} s" : amounts ].compact.join(" × ")
    }.join("; ")
  end

  private
    def lift_figure(exercise, sets)
      sets = sets.reject(&:warmup_set?).presence || sets
      return seconds_text(sets.filter_map(&:target_seconds).max) if exercise.hold?

      load_text(sets.filter_map(&:target_load_kg).max, exercise) || reps_text(sets.last.target_reps_min, sets.last.target_reps_max)
    end
end
