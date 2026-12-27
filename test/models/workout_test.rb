require "test_helper"

class WorkoutTest < ActiveSupport::TestCase
  test "cannot finish before it starts" do
    assert_not users(:one).workouts.build(name: "Legs", started_at: Time.current, finished_at: 1.hour.ago).valid?
  end

  test "rejects another user's planned workout" do
    workout = users(:two).workouts.build(name: "Push", started_at: Time.current, planned_workout: planned_workouts(:push_day))

    assert_not workout.valid?
  end
end
