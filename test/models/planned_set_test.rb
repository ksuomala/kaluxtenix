require "test_helper"

class PlannedSetTest < ActiveSupport::TestCase
  test "maximum reps cannot be below minimum reps" do
    assert_not planned_sets(:bench).tap { |set| set.target_reps_max = 3 }.valid?
  end

  test "rejects another user's exercise" do
    assert_not planned_sets(:bench).tap { |set| set.exercise = exercises(:other_users_squat) }.valid?
  end
end
