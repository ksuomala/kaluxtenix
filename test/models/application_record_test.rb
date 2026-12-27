require "test_helper"

class ApplicationRecordTest < ActiveSupport::TestCase
  test "keeps an id supplied by the client" do
    id = SecureRandom.uuid_v7

    assert_equal id, users(:one).body_weights.create!(id:, measured_on: Date.current, weight_kg: 80).id
  end

  test "generates a version 7 UUID when no id is supplied" do
    assert_equal "7", users(:one).body_weights.create!(measured_on: Date.current, weight_kg: 80).id[14]
  end
end
