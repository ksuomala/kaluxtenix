require "test_helper"

class BodyWeightTest < ActiveSupport::TestCase
  test "one entry per day, and a deleted entry frees its day" do
    entry = users(:one).body_weights.create!(measured_on: Date.current, weight_kg: 80.4)
    second = users(:one).body_weights.build(measured_on: Date.current, weight_kg: 80.1)
    assert_not second.valid?

    entry.soft_delete!
    assert second.save
  end

  test "weight must be positive" do
    assert_not users(:one).body_weights.build(measured_on: Date.current, weight_kg: 0).valid?
  end
end
