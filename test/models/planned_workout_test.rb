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
end
