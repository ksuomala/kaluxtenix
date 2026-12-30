require "test_helper"

class ProgramsHelperTest < ActionView::TestCase
  include FormatHelper

  test "names days with and without a date" do
    program = programs(:strength)
    assert_equal "Week 2, Wednesday", day_text(program, 2, 3)
    assert_equal "Sunday", day_text(program, nil, 7)
    assert_equal "No day", day_text(program, nil, nil)

    program.starts_on = "2026-12-14"
    assert_equal "Week 4, Monday 4 January", day_text(program, 4, 1)
  end

  test "sums up a program" do
    assert_equal "1 week", program_period(programs(:strength))
    assert_equal "6 weeks from 14 Dec 2026", program_period(Program.new(weeks: 6, starts_on: "2026-12-14"))
  end

  test "shows the first two exercises with their heaviest working set" do
    workout = planned_workouts(:push_day)
    workout.planned_sets.create!(exercise: exercises(:bench_press), position: 2, target_load_kg: 120, set_type: "warmup")
    workout.planned_sets.create!(exercise: exercises(:bench_press), position: 3, target_load_kg: 82.5)
    workout.planned_sets.create!(exercise: exercises(:pull_up), position: 4)

    assert_equal [ [ "Bench Press", "82.5 kg" ], [ "L-sit", "20 s" ] ], main_lifts(workout)
  end

  test "shows the reps of an exercise without a load" do
    planned_sets(:bench).update!(target_load_kg: nil)

    assert_equal [ "Bench Press", "5–8 reps" ], main_lifts(planned_workouts(:push_day)).first
  end

  test "names the workouts a copy would meet, but not started ones or itself" do
    program = programs(:strength)
    program.update!(weeks: 3)
    [ [ "Legs", 1, 3 ], [ "Push day", 2, 1 ], [ "Legs", 3, 1 ], [ "Arms", 3, 1 ], [ "Whenever", nil, 1 ] ].each do |name, week, day|
      program.planned_workouts.create!(name:, week:, day:)
    end
    program.planned_workouts.create!(name: "Started", week: 2, day: 5).start_workout!

    assert_equal({ "1-3" => "Legs", "2-1" => "Push day", "3-1" => "Legs and Arms", "later-1" => "Push day, Legs, and Arms" },
      occupied_days(program.reload.planned_workouts.first))
  end

  test "groups results by load" do
    sets = [ [ 80, 7 ], [ 80, 6 ], [ 70, 9 ] ].map { |load_kg, reps| WorkoutSet.new(exercise: exercises(:bench_press), load_kg:, reps:) }
    assert_equal "80 kg × 7, 6; 70 kg × 9", results_text(sets)

    sets = [ 20, 18 ].map { |seconds| WorkoutSet.new(exercise: exercises(:l_sit), seconds:) }
    assert_equal "20, 18 s", results_text(sets)

    assert_equal "BW × 8", results_text([ WorkoutSet.new(exercise: exercises(:pull_up), reps: 8) ])
  end
end
