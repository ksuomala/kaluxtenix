require "test_helper"

class FormatHelperTest < ActionView::TestCase
  test "numbers have no trailing zeros" do
    assert_equal [ "80", "77.5", "1.25", "−0.36" ], [ BigDecimal("80.00"), 77.5, 1.25, -0.36 ].map { |value| plain_number(value) }
    assert_nil plain_number(nil)
  end

  test "load depends on the exercise" do
    assert_equal [ "80 kg", "0 kg", nil ], [ 80, 0, nil ].map { |value| load_text(value, exercises(:bench_press)) }
    assert_equal [ "+10 kg", "−15 kg", "BW", "BW" ], [ 10, -15, 0, nil ].map { |value| load_text(value, exercises(:pull_up)) }
    assert_equal [ "+2.5", "BW" ], [ 2.5, nil ].map { |value| load_value(value, exercises(:l_sit)) }
  end

  test "reps" do
    assert_equal [ "6–8 reps", "5 reps", "5 reps", "1 rep" ], [ reps_text(6, 8), reps_text(5, 5), reps_text(5, nil), reps_text(1) ]
    assert_nil reps_text(nil)
  end

  test "times" do
    assert_equal [ "0:00", "0:09", "3:00", "1:02:03" ], [ 0, 9, 180, 3723 ].map { |seconds| clock(seconds) }
    assert_equal "20 s", seconds_text(20)
    assert_nil clock(nil)
    assert_nil seconds_text(nil)
  end

  test "targets" do
    assert_equal "5–8 reps at 80 kg, RPE 8", target_text(planned_sets(:bench))
    assert_equal "20 s", target_text(planned_sets(:l_sit))
    assert_equal "", target_text(PlannedSet.new(exercise: exercises(:pull_up)))
    assert_equal "5 reps at +10 kg", target_text(PlannedSet.new(exercise: exercises(:pull_up), target_reps_min: 5, target_load_kg: 10))
  end
end
