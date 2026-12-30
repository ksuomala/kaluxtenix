require "test_helper"

class BodyWeightTrendTest < ActiveSupport::TestCase
  TODAY = Date.new(2027, 1, 28)

  test "nothing to show without entries" do
    trend = trend_of({})

    assert_equal [ [], {}, [], [] ], [ trend.entries, trend.days, trend.runs, trend.ticks ]
    assert_nil trend.average_kg
    assert_nil trend.weekly_change_kg
    assert_not trend.current?
  end

  test "one entry is its own average and has no weekly change" do
    trend = trend_of({ 0 => 80.4 })

    assert_equal [ 80.4, 1 ], trend.entries.sole.then { |entry| [ entry.average_kg, entry.days_averaged ] }
    assert_nil trend.weekly_change_kg
    assert trend.current?
    assert_equal [ 79, 80, 81, 82 ], trend.ticks
  end

  test "averages count the days that have a weight, also from before the period" do
    trend = trend_of({ 30 => 90, 26 => 80, 0 => 80 }, from: TODAY - 27)

    assert_equal [ 26, 0 ], trend.entries.map { |entry| (TODAY - entry.date).to_i }
    assert_equal [ [ 85, 2 ], [ 80, 1 ] ], trend.entries.map { |entry| [ entry.average_kg, entry.days_averaged ] }
  end

  test "the latest average is current for a week" do
    assert trend_of({ 6 => 80 }).current?
    assert_not trend_of({ 7 => 80 }).current?
  end

  test "days run from the first entry to the last, with nil for the missing ones" do
    trend = trend_of({ 5 => 81, 2 => 80 })

    assert_equal [ 5, 4, 3, 2 ], trend.days.keys.map { |date| (TODAY - date).to_i }
    assert_equal [ 81, nil, nil, 80 ], trend.days.values.map { |entry| entry&.weight_kg }
  end

  test "the average line breaks where two averages have no day in common" do
    trend = trend_of({ 20 => 81, 14 => 81, 7 => 80, 6 => 80 })

    assert_equal [ [ 20, 14 ], [ 7, 6 ] ], trend.runs.map { |run| run.map { |entry| (TODAY - entry.date).to_i } }
  end

  test "the scale has round steps of at least 1 kg and covers every weight and average" do
    assert_equal [ 79, 80, 81, 82 ], trend_of({ 2 => 81.7, 1 => 79.7, 0 => 80.2 }).ticks
    assert_equal [ 78, 80, 82, 84 ], trend_of({ 2 => 83.2, 0 => 79.1 }).ticks
    assert_equal [ 0, 50, 100, 150 ], trend_of({ 1 => 30, 0 => 150 }).ticks
    assert_equal [ 0, 500, 1000, 1500 ], trend_of({ 1 => 0.1, 0 => 999.9 }).ticks

    trend = trend_of({ 28 => 90, 27 => 80 }, from: TODAY - 27)
    assert_operator trend.ticks.last, :>=, 85
  end

  private
    def trend_of(weights, from: TODAY - 27)
      BodyWeight.delete_all
      weights.each { |days_ago, weight_kg| users(:one).body_weights.create!(measured_on: TODAY - days_ago, weight_kg:) }
      BodyWeightTrend.new(users(:one), from:, to: TODAY)
    end
end
