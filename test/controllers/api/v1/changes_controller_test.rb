require "test_helper"

class Api::V1::ChangesControllerTest < ActionDispatch::IntegrationTest
  test "a full sync, then only what changed, including deletions" do
    first = api(:get, "/changes")
    assert_equal({ "exercise" => 3, "program" => 1 }, first["changes"].pluck("type").tally)
    assert_not first["has_more"]

    assert_empty api(:get, "/changes?cursor=#{first["cursor"]}")["changes"]
    assert_equal first["cursor"], response.parsed_body["cursor"]

    api(:put, "/body_weights/2027-01-04", { weight_kg: 80 })
    api(:delete, "/exercises/#{exercises(:pull_up).id}")
    changes = api(:get, "/changes?cursor=#{first["cursor"]}")["changes"]

    assert_equal [ [ "body_weight", false ], [ "exercise", true ] ], changes.map { |change| change.values_at("type", "deleted") }
    assert_equal 80.0, changes.first.dig("data", "weight_kg")
    assert_nil changes.last["data"]
  end

  test "changing or deleting a nested set resends its parent" do
    cursor = api(:get, "/changes")["cursor"]
    planned_sets(:bench).update!(target_load_kg: 85)
    change = api(:get, "/changes?cursor=#{cursor}")
    assert_equal [ "program" ], change["changes"].pluck("type")

    planned_sets(:bench).soft_delete!
    program = api(:get, "/changes?cursor=#{change["cursor"]}")["changes"].sole["data"]
    assert_equal [ "L-sit" ], program["workouts"].sole["sets"].pluck("exercise_name")
  end

  test "pages through records with the same timestamp" do
    Exercise.where(user: users(:one)).update_all(updated_at: Time.current)
    ids, cursor = [], nil
    loop do
      feed = ChangeFeed.new(users(:one), cursor:, page_size: 1)
      ids += feed.records.map(&:id)
      cursor = feed.cursor
      break unless feed.more?
    end

    assert_equal 4, ids.size
    assert_equal ids.uniq, ids
  end

  test "rejects a bad cursor" do
    api(:get, "/changes?cursor=nonsense")

    assert_response :bad_request
  end
end
