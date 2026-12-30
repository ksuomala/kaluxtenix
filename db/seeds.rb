# db:prepare seeds a new production database, which must not get a known password.
return if Rails.env.production?

user = User.find_or_create_by!(email_address: "dev@example.com") { |u| u.password = "password" }

StarterExercises.add_to(user)

return if user.programs.any?

# Columns: sets, reps, RPE, rest in seconds, one load per week (seconds for holds), results of week 1.
days = {
  1 => [ "Upper A", {
    "Bench Press" => [ 3, 6..8, 8, 180, [ 75, 77.5, 80, 80, 82.5, 65 ], [ 8, 8, 7 ] ],
    "Pull-up" => [ 3, 5..8, 8, 150, [ 7.5, 10, 10, 10, 12.5, 0 ], [ 7, 6, 6 ] ],
    "Dip" => [ 3, 8..10, nil, 0, [ 0, 2.5, 5, 5, 7.5, 0 ], [ 10, 9, 9 ] ],
    "L-sit" => [ 3, nil, nil, 90, [ 15, 18, 20, 20, 25, 15 ], [ 15, 15, 15 ] ]
  } ],
  3 => [ "Lower", {
    "Back Squat" => [ 4, 5..5, 8, 180, [ 97.5, 100, 102.5, 105, 107.5, 85 ], [ 5, 5, 5, 5 ] ],
    "Deadlift" => [ 2, 5..5, 8, 180, [ 120, 125, 127.5, 130, 135, 105 ], [ 5, 5 ] ],
    "Pistol Squat" => [ 3, 5..6, nil, 120, [ 0, 0, 0, 0, 0, 0 ], [ 5, 5, 5 ] ]
  } ],
  5 => [ "Skills and upper B", {
    "Tuck Planche" => [ 5, nil, nil, 120, [ 8, 10, 12, 12, 15, 8 ], [ 8, 8, 8, 8, 7 ] ],
    "Tuck Front Lever" => [ 4, nil, nil, 120, [ 12, 12, 15, 15, 18, 10 ], [ 12, 12, 11, 10 ] ],
    "Overhead Press" => [ 3, 6..8, 8, 150, [ 45, 47.5, 50, 50, 52.5, 40 ], [ 8, 8, 7 ] ],
    "Muscle-up" => [ 3, 3..5, nil, 150, [ -20, -20, -15, -15, -10, -20 ], [ 4, 4, 3 ] ]
  } ]
}
warmups = { "Bench Press" => [ [ 40, 10 ], [ 60, 5 ] ] }
supersets = { "Dip" => 1, "L-sit" => 1 }
exercises = user.exercises.index_by(&:name)

user.transaction do
  program = user.programs.create!(name: "Winter strength", active: true, starts_on: Date.current.beginning_of_week - 1.week)

  6.times do |week|
    days.each do |day, (name, plan)|
      planned_workout = program.planned_workouts.create!(name:, week: week + 1, day:)

      sets = plan.flat_map do |exercise, (count, reps, target_rpe, rest_seconds, weekly, _)|
        target = reps ? { target_reps_min: reps.min, target_reps_max: reps.max, target_load_kg: weekly[week] } : { target_seconds: weekly[week] }
        warmup = warmups.fetch(exercise, []).map do |load, count|
          { set_type: "warmup", target_reps_min: count, target_reps_max: count, target_load_kg: load, rest_seconds: 60 }
        end
        working = { target_rpe:, rest_seconds:, superset_group: supersets[exercise], **target }

        [ *warmup, *Array.new(count) { working } ].map { |attributes| { exercise: exercises.fetch(exercise), **attributes } }
      end
      sets.each_with_index { |attributes, position| planned_workout.planned_sets.create!(position:, **attributes) }
    end
  end

  program.planned_workouts.where(week: 1).each do |planned_workout|
    started_at = planned_workout.scheduled_on.in_time_zone.change(hour: 18, min: 4)
    results = days.fetch(planned_workout.day).last.transform_values { |row| row.last.each }
    workout = planned_workout.start_workout!(started_at:)

    workout.workout_sets.includes(:exercise).each_with_index do |set, index|
      amount = set.warmup_set? ? set.target_reps_min : results.fetch(set.exercise.name).next
      set.update!(
        load_kg: set.target_load_kg, rpe: set.target_rpe, completed_at: started_at + (index * 4).minutes,
        **(set.exercise.hold? ? { seconds: amount } : { reps: amount })
      )
    end
    workout.update!(finished_at: started_at + 65.minutes)
  end
end
