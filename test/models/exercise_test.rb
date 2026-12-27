require "test_helper"

class ExerciseTest < ActiveSupport::TestCase
  test "names are unique per user, ignoring case" do
    assert_not users(:one).exercises.build(name: " bench  press", tracking_type: "weighted").valid?
    assert users(:two).exercises.build(name: "Bench Press", tracking_type: "weighted").valid?
  end

  test "a deleted exercise frees its name" do
    exercises(:bench_press).soft_delete!

    assert users(:one).exercises.create!(name: "Bench Press", tracking_type: "weighted")
  end

  test "rejects an unknown tracking type" do
    assert_not users(:one).exercises.build(name: "Run", tracking_type: "cardio").valid?
  end
end
