require "test_helper"

class WorkoutSetTest < ActiveSupport::TestCase
  setup do
    @workout = users(:one).workouts.create!(name: "Evening", started_at: Time.current)
  end

  test "a completed weighted set needs reps and load" do
    assert_not completed_set(:bench_press, reps: 5).valid?
    assert_not completed_set(:bench_press, load_kg: 80).valid?
    assert completed_set(:bench_press, reps: 5, load_kg: 80).valid?
  end

  test "a completed bodyweight set needs only reps" do
    assert_not completed_set(:pull_up).valid?
    assert completed_set(:pull_up, reps: 10).valid?
  end

  test "a completed hold needs seconds" do
    assert_not completed_set(:l_sit, reps: 1).valid?
    assert completed_set(:l_sit, seconds: 20).valid?
  end

  test "only bodyweight and hold exercises can be assisted" do
    assert completed_set(:pull_up, reps: 10, load_kg: -20).valid?
    assert completed_set(:l_sit, seconds: 20, load_kg: -10).valid?
    assert_not completed_set(:bench_press, reps: 5, load_kg: -20).valid?
  end

  test "an uncompleted set needs no results" do
    assert @workout.workout_sets.build(exercise: exercises(:bench_press), position: 0).valid?
  end

  test "rejects another user's exercise" do
    assert_not completed_set(:other_users_squat, reps: 5, load_kg: 80).valid?
  end

  private
    def completed_set(exercise, **results)
      @workout.workout_sets.build(exercise: exercises(exercise), position: 0, completed_at: Time.current, **results)
    end
end
