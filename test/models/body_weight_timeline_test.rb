require "test_helper"

class BodyWeightTimelineTest < ActiveSupport::TestCase
  test "uses the latest entry up to the date, or the first one before that" do
    assert_nil BodyWeightTimeline.new(users(:one)).on(Date.current)

    users(:one).body_weights.create!(measured_on: "2027-01-05", weight_kg: 80)
    users(:one).body_weights.create!(measured_on: "2027-01-10", weight_kg: 82)
    timeline = BodyWeightTimeline.new(users(:one))

    weights = %w[ 2027-01-01 2027-01-05 2027-01-09 2027-01-10 2027-02-01 ].map { |date| timeline.on(Date.parse(date)) }
    assert_equal [ 80, 80, 80, 82, 82 ], weights
  end
end
