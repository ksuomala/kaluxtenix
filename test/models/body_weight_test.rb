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

  test "the entry for a day is the live one, else a deleted one brought back, else a new one" do
    user, date = users(:one), Date.current
    assert BodyWeight.entry_for(user, date).new_record?

    deleted = user.body_weights.create!(measured_on: date, weight_kg: 80).tap(&:soft_delete!)
    assert_equal deleted, BodyWeight.entry_for(user, date)
    assert_not BodyWeight.entry_for(user, date).deleted?

    live = user.body_weights.create!(measured_on: date, weight_kg: 81)
    assert_equal live, BodyWeight.entry_for(user, date)
    assert BodyWeight.entry_for(users(:two), date).new_record?
  end

  test "a typed weight may use a comma and must be plausible" do
    typed = { "80.4" => 80.4, " 80,45 " => 80.45, "80." => 80, "30" => 30, "300" => 300 }
    assert_equal typed.values, typed.keys.map { |text| BodyWeight.typed_kg(text) }

    [ nil, "", "abc", "0", "804", "8", "-80", "80 kg", "8e1", "80.4.1", "80\n81" ].each { |text| assert_nil BodyWeight.typed_kg(text) }
  end
end
