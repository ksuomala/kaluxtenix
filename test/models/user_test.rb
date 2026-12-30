require "test_helper"

class UserTest < ActiveSupport::TestCase
  test "downcases and strips email_address" do
    user = User.new(email_address: " DOWNCASED@EXAMPLE.COM ")
    assert_equal("downcased@example.com", user.email_address)
  end

  test "email_address must be valid and unique" do
    assert_not User.new(email_address: "nope", password: "password").valid?
    assert_not User.new(email_address: "ONE@example.com", password: "password").valid?
    assert User.new(email_address: "new@example.com", password: "password").valid?
  end

  test "password needs at least 8 characters" do
    assert_not User.new(email_address: "new@example.com", password: "short").valid?
  end

  test "takes the browser's time zone only while it has none of its own" do
    user = users(:one)
    user.adopt_time_zone("Mars/Olympus")
    user.adopt_time_zone(nil)
    assert_equal "UTC", user.reload.time_zone

    user.adopt_time_zone("Europe/Helsinki")
    user.adopt_time_zone("Asia/Tokyo")
    assert_equal "Europe/Helsinki", user.reload.time_zone
  end
end
