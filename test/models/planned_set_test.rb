require "test_helper"

class PlannedSetTest < ActiveSupport::TestCase
  test "maximum reps cannot be below minimum reps" do
    assert_not planned_sets(:bench).tap { |set| set.target_reps_max = 3 }.valid?
  end

  test "rejects another user's exercise" do
    assert_not planned_sets(:bench).tap { |set| set.exercise = exercises(:other_users_squat) }.valid?
  end

  test "repeats a set with the same targets at another position" do
    bench = planned_sets(:bench)
    again = bench.dup.tap { |set| set.position = 5 }
    assert again.repeats?(bench)

    { set_type: "warmup", target_load_kg: 82.5, superset_group: 1, rest_seconds: nil, exercise: exercises(:pull_up) }.each do |attribute, value|
      assert_not again.dup.tap { |set| set.public_send(:"#{attribute}=", value) }.repeats?(bench), attribute
    end
  end
end
