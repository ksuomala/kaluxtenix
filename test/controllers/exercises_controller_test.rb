require "test_helper"

class ExercisesControllerTest < ActionDispatch::IntegrationTest
  setup { sign_in_as users(:one) }

  test "creates an exercise" do
    post exercises_path, params: { name: "Nordic curl", tracking_type: "bodyweight", primary_muscle: "Hamstrings" }, as: :json

    assert_response :created
    exercise = users(:one).exercises.find(response.parsed_body["id"])
    assert_equal [ "Nordic curl", "bodyweight", "hamstrings" ], exercise.values_at(:name, :tracking_type, :primary_muscle)
  end

  test "repeating a request with the same id does not fail" do
    body = { id: SecureRandom.uuid, name: "Nordic curl", tracking_type: "bodyweight", primary_muscle: "" }

    assert_difference -> { Exercise.count }, 1 do
      2.times { post exercises_path, params: body, as: :json }
    end
    assert_response :created
    assert_equal body[:id], response.parsed_body["id"]
  end

  test "reports what is wrong" do
    post exercises_path, params: { name: "bench press", tracking_type: "weighted" }, as: :json

    assert_response :unprocessable_content
    assert_equal [ { "path" => "name", "message" => "has already been taken" } ], response.parsed_body.dig("error", "details")
  end

  test "saves a note on the latest version" do
    patch exercise_path(exercises(:bench_press)), params: { notes: "Seat 4" }, as: :json
    assert_response :conflict

    patch exercise_path(exercises(:bench_press)), params: { notes: "Seat 4" }, headers: response.headers.slice("X-Version"), as: :json
    assert_response :no_content
    assert_equal "Seat 4", exercises(:bench_press).reload.notes
  end

  test "another user's exercise is not found" do
    patch exercise_path(exercises(:other_users_squat)), params: { notes: "Mine" }, as: :json

    assert_response :not_found
  end
end
