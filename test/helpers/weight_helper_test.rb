require "test_helper"

class WeightHelperTest < ActionView::TestCase
  include FormatHelper

  test "weights have at least one decimal and averages always two" do
    assert_equal [ "80.0", "80.4", "80.45", nil ], [ 80, 80.4, 80.45, nil ].map { |kg| weight_text(kg&.to_d) }
    assert_equal [ "80.00", "80.43", nil ], [ 80, 80.4286, nil ].map { |kg| weight_average(kg) }
  end

  test "a change has a sign unless it rounds to nothing" do
    assert_equal [ "+0.35", "−0.35", "0.00", "0.00" ], [ 0.351, -0.351, 0, -0.001 ].map { |kg| weight_change(kg.to_d) }
  end

  test "the average says when days are missing, and nothing about them once it is old" do
    travel_to Date.new(2027, 1, 28) do
      assert_equal "Average, 1 of 7 days", weight_average_title(trend_of(28 => 80))
      assert_equal "7-day average", weight_average_title(trend_of((21..27).to_h { |day| [ day, 80 ] }))
      BodyWeight.delete_all
      assert_equal "7-day average", weight_average_title(trend_of(2 => 80))
    end
  end

  test "a day names its year only when it is another one" do
    travel_to Date.new(2027, 1, 4) do
      assert_equal "Sunday 3 January", weight_day(Date.new(2027, 1, 3))
      assert_equal "Thursday 31 December 2026", weight_day(Date.new(2026, 12, 31))
    end
  end

  test "the chart is drawn in days and kg, with a break in the line at a gap" do
    trend = trend_of(1 => 80, 2 => 81, 11 => 80)

    assert_equal [ 79, 80, 81, 82 ], trend.ticks
    assert_equal "M0.5 2.0h.001M1.5 1.0h.001M10.5 2.0h.001", weight_squares(trend, trend.entries)
    assert_equal "M0.5 2.0L1.5 1.5M10.5 2.0", weight_line(trend)
  end

  test "the chart is described in words" do
    travel_to Date.new(2027, 1, 28) do
      assert_equal "Body weight from 1 January to 28 January. One weight, 80.4 kg on Saturday 2 January.",
        weight_chart_label(trend_of(2 => 80.4))
      assert_equal "Body weight from 1 January to 28 January. 2 daily weights, with a 7-day average that goes from 80.40 kg to 80.20 kg.",
        weight_chart_label(trend_of(3 => 80))
    end
  end

  private
    def trend_of(weights)
      weights.each { |day, weight_kg| users(:one).body_weights.create!(measured_on: Date.new(2027, 1, day), weight_kg:) }
      BodyWeightTrend.new(users(:one), from: Date.new(2027, 1, 1), to: Date.new(2027, 1, 28))
    end
end
