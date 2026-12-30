require "test_helper"

class PlannedWorkoutTest < ActiveSupport::TestCase
  test "starting a workout copies the planned sets in order" do
    workout = planned_workouts(:push_day).start_workout!
    bench, l_sit = workout.workout_sets.to_a

    assert_equal users(:one), workout.user
    assert_equal exercises(:bench_press), bench.exercise
    assert_equal [ 5, 8, 80, 8, 180 ],
      bench.values_at(:target_reps_min, :target_reps_max, :target_load_kg, :target_rpe, :rest_seconds)
    assert_equal [ 1, 20 ], l_sit.values_at(:superset_group, :target_seconds)
    assert_nil bench.completed_at
  end

  test "later plan changes leave started workouts alone" do
    workout = planned_workouts(:push_day).start_workout!
    planned_sets(:bench).update!(target_load_kg: 100)
    planned_sets(:l_sit).soft_delete!

    assert_equal 80, workout.workout_sets.reload.first.target_load_kg
    assert_equal 2, workout.workout_sets.size
  end

  test "is scheduled by the program's start, week and day" do
    programs(:strength).update!(starts_on: "2026-12-14")
    workout = programs(:strength).planned_workouts.build(name: "Legs", week: 4, day: 3)

    assert_equal Date.new(2027, 1, 6), workout.scheduled_on
  end

  test "day 1 is Monday even when the program starts later in the week" do
    programs(:strength).update!(starts_on: "2026-12-16")

    assert_equal Date.new(2026, 12, 14), programs(:strength).planned_workouts.first.scheduled_on
  end

  test "is not scheduled without a start, week or day" do
    assert_nil planned_workouts(:push_day).scheduled_on

    program = Program.new(starts_on: "2026-12-14")
    assert_nil PlannedWorkout.new(program:, day: 1).scheduled_on
    assert_nil PlannedWorkout.new(program:, week: 1).scheduled_on
  end

  test "a copy has its own sets and comes last on its day" do
    planned_workouts(:push_day).update!(notes: "Heavy")
    copy = planned_workouts(:push_day).copy_to!(week: 2, day: 4)

    assert_equal [ "Push day", "Heavy", 2, 4, 1 ], copy.values_at(:name, :notes, :week, :day, :position)
    assert_equal planned_workouts(:push_day).planned_sets.map(&:copyable_attributes), copy.planned_sets.map(&:copyable_attributes)
    assert_empty planned_workouts(:push_day).planned_sets.ids & copy.planned_sets.ids
  end

  test "a copy can replace what is planned on the day, but not what was started" do
    program = programs(:strength)
    planned = program.planned_workouts.create!(name: "Legs", week: 2, day: 1)
    started = program.planned_workouts.create!(name: "Arms", week: 2, day: 1)
    started.start_workout!
    planned_workouts(:push_day).copy_to!(week: 2, day: 1, replace: true)

    assert planned.reload.deleted?
    assert_equal [ "Arms", "Push day" ], program.planned_workouts.where(week: 2).pluck(:name)
  end

  test "replacing its own day keeps the workout" do
    planned_workouts(:push_day).copy_to!(week: 1, day: 1, replace: true)

    assert_not planned_workouts(:push_day).reload.deleted?
  end

  test "copies to all later weeks of the program" do
    program = programs(:strength)
    program.update!(weeks: 4)
    first = program.planned_workouts.create!(name: "Legs", week: 1, day: 3)
    old = program.planned_workouts.create!(name: "Legs", week: 3, day: 1)
    program.planned_workouts.create!(name: "Someday")

    planned_workouts(:push_day).copy_to_later_weeks!(day: 1, replace: true)
    assert old.reload.deleted?
    assert_equal [ [ 1, "Push day" ], [ 1, "Legs" ], [ 2, "Push day" ], [ 3, "Push day" ], [ 4, "Push day" ], [ nil, "Someday" ] ],
      program.planned_workouts.reload.pluck(:week, :name)
    assert_equal [ first.reload.position ], program.planned_workouts.where(day: 3).pluck(:position)
  end

  test "all weeks are later for a workout without a week" do
    programs(:strength).update!(weeks: 3)
    someday = programs(:strength).planned_workouts.create!(name: "Someday")
    someday.copy_to_later_weeks!(day: 5)

    assert_equal [ 1, 2, 3 ], programs(:strength).planned_workouts.where(day: 5).pluck(:week)
    assert_nil someday.reload.week
  end

  test "is done when the latest workout from it is finished" do
    planned = planned_workouts(:push_day)
    assert_not planned.done?

    planned.start_workout!(started_at: 2.hours.ago).update!(finished_at: 1.hour.ago)
    assert planned.reload.done?

    again = planned.start_workout!
    assert_equal again, planned.reload.latest_workout
    assert_not planned.done?
  end
end
