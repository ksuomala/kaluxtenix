require "test_helper"

class StarterExercisesTest < ActiveSupport::TestCase
  test "adds what the user lacks, and nothing the second time" do
    kept = exercises(:bench_press)
    total = StarterExercises::LIST.values.sum(&:size)

    assert_difference -> { users(:one).exercises.count }, total - 3 do
      StarterExercises.add_to(users(:one))
    end
    assert_equal kept, users(:one).exercises.find_by(name: "Bench Press")
    assert_empty StarterExercises.add_to(users(:one))
  end
end
