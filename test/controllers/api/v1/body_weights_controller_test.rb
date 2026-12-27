require "test_helper"

class Api::V1::BodyWeightsControllerTest < ActionDispatch::IntegrationTest
  test "setting a day twice keeps one entry" do
    api(:put, "/body_weights/2027-01-04", { weight_kg: 80.4 }, token: api_token("agent"))
    assert_response :created
    assert_equal 80.1, api(:put, "/body_weights/2027-01-04", { weight_kg: 80.1 })["weight_kg"]
    assert_response :ok

    assert_equal 1, users(:one).body_weights.count
  end

  test "a deleted day can be set again" do
    api(:put, "/body_weights/2027-01-04", { weight_kg: 80 })
    api(:delete, "/body_weights/2027-01-04")
    assert_response :no_content
    api(:put, "/body_weights/2027-01-04", { weight_kg: 81 })
    assert_response :created

    assert_equal 1, BodyWeight.where(user: users(:one)).count
  end

  test "lists entries with a 7-day average and weekly change" do
    (1..14).each { |day| users(:one).body_weights.create!(measured_on: Date.new(2027, 1, day), weight_kg: day <= 7 ? 80 : 81) }
    list = api(:get, "/body_weights?from=2027-01-10&to=2027-01-14")

    assert_equal 5, list["data"].size
    assert_equal 80.43, list["data"].first["average_kg"]
    assert_equal [ 81.0, 1.0 ], list.values_at("average_kg", "weekly_change_kg")
  end

  test "handles no entries and bad input" do
    assert_nil api(:get, "/body_weights")["average_kg"]
    api(:put, "/body_weights/someday", { weight_kg: 80 })
    assert_response :bad_request
    api(:put, "/body_weights/2027-01-04", { weight_kg: 0 })
    assert_response :unprocessable_content
  end
end
