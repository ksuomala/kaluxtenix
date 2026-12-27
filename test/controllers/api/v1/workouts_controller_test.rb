require "test_helper"

class Api::V1::WorkoutsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @id = SecureRandom.uuid_v7
    @workout = {
      name: "Evening", started_at: "2027-01-04T18:00:00Z", finished_at: "2027-01-04T19:00:00Z",
      sets: [
        { id: SecureRandom.uuid_v7, exercise_id: exercises(:bench_press).id, reps: 5, load_kg: 82.5, rpe: 8.5, completed_at: "2027-01-04T18:10:00Z" },
        { id: SecureRandom.uuid_v7, exercise_id: exercises(:pull_up).id, reps: 8, load_kg: -10, completed_at: "2027-01-04T18:20:00Z" },
        { id: SecureRandom.uuid_v7, exercise_id: exercises(:l_sit).id, seconds: 25, completed_at: "2027-01-04T18:30:00Z" }
      ]
    }
  end

  test "sending a full workout twice creates no duplicates" do
    first = api(:put, "/workouts/#{@id}", @workout)
    assert_response :created

    assert_no_difference [ "Workout.count", "WorkoutSet.count" ] do
      assert_equal first, api(:put, "/workouts/#{@id}", @workout)
      assert_response :ok
    end
    assert_equal [ 82.5, -10.0, nil ], first["sets"].pluck("load_kg")
    assert_equal @workout[:sets].pluck(:id), first["sets"].pluck("id")
  end

  test "the list of sets is complete: missing sets are deleted, order is kept, omitted fields stay" do
    api(:put, "/workouts/#{@id}", @workout)
    bench, pull_up, = @workout[:sets]
    updated = api(:patch, "/workouts/#{@id}", { sets: [ { id: pull_up[:id], reps: 9 }, { id: bench[:id] } ] })

    assert_equal [ pull_up[:id], bench[:id] ], updated["sets"].pluck("id")
    assert_equal [ 9, 5 ], updated["sets"].pluck("reps")
    assert_equal(-10.0, updated["sets"].first["load_kg"])
    assert_equal "Evening", updated["name"]
  end

  test "leaving out sets keeps them" do
    api(:put, "/workouts/#{@id}", @workout)

    assert_equal 3, api(:patch, "/workouts/#{@id}", { notes: "Good" })["sets"].size
  end

  test "a bad set saves nothing and reports where the problem is" do
    @workout[:sets][1].delete(:reps)

    assert_no_difference [ "Workout.count", "WorkoutSet.count" ] do
      error = api(:put, "/workouts/#{@id}", @workout)["error"]
      assert_response :unprocessable_content
      assert_equal [ "sets[1].reps" ], error["details"].pluck("path")
    end
  end

  test "rejects unknown fields and malformed values instead of dropping them" do
    {
      { weight: 1 } => "weight",
      { finished_at: "tomorrow-ish" } => "finished_at",
      { sets: {} } => "sets",
      { sets: [ 1 ] } => "sets[0]",
      { sets: [ { id: "1" } ] } => "sets[0].id",
      { sets: [ { exercise_id: exercises(:bench_press).id, weight_kg: 80 } ] } => "sets[0].weight_kg",
      { sets: [ { exercise_id: exercises(:bench_press).id, reps: [ 5 ] } ] } => "sets[0].reps"
    }.each do |change, path|
      error = api(:put, "/workouts/#{@id}", @workout.merge(change))["error"]
      assert_response :unprocessable_content
      assert_equal [ path ], error["details"].pluck("path")
    end
  end

  test "rejects numbers the database cannot hold" do
    @workout[:sets][0][:reps] = 10**12
    api(:put, "/workouts/#{@id}", @workout)

    assert_response :unprocessable_content
  end

  test "rejects invalid JSON" do
    put "/api/v1/workouts/#{@id}", params: "{", headers: { "Authorization" => "Bearer #{api_token.plaintext}", "Content-Type" => "application/json" }

    assert_response :bad_request
  end

  test "another user's records are out of reach" do
    other = users(:two).workouts.create!(name: "Theirs", started_at: Time.current)
    their_set = other.workout_sets.create!(exercise: exercises(:other_users_squat), position: 0)

    api(:get, "/workouts/#{other.id}")
    assert_response :not_found
    api(:put, "/workouts/#{other.id}", @workout)
    assert_response :conflict
    api(:put, "/workouts/#{@id}", @workout.merge(sets: [ { id: their_set.id, exercise_id: exercises(:bench_press).id } ]))
    assert_response :conflict
    api(:put, "/workouts/#{@id}", @workout.merge(sets: [ { exercise_id: exercises(:other_users_squat).id } ]))
    assert_response :unprocessable_content
    api(:delete, "/workouts/#{other.id}")
    assert_response :not_found

    assert_equal [ "Theirs", nil ], other.reload.values_at(:name, :deleted_at)
  end

  test "a deleted workout stays deleted" do
    api(:put, "/workouts/#{@id}", @workout)
    2.times do
      api(:delete, "/workouts/#{@id}")
      assert_response :no_content
    end

    api(:put, "/workouts/#{@id}", @workout)
    assert_response :gone
    assert_empty api(:get, "/workouts")["data"]
  end

  test "PATCH does not create" do
    api(:patch, "/workouts/#{@id}", @workout)

    assert_response :not_found
  end

  test "lists newest first and pages" do
    3.times { |day| api(:post, "/workouts", { name: "Day #{day}", started_at: "2027-01-0#{day + 1}T18:00:00Z" }) }

    page = api(:get, "/workouts?limit=2")
    assert_equal [ "Day 2", "Day 1" ], page["data"].pluck("name")
    page = api(:get, "/workouts?limit=2&before=#{page["next_before"]}")
    assert_equal [ "Day 0" ], page["data"].pluck("name")
    assert_nil page["next_before"]

    api(:get, "/workouts?before=yesterday")
    assert_response :bad_request
  end

  test "starting a planned workout copies targets, once per id" do
    body = { id: @id, planned_workout_id: planned_workouts(:push_day).id, started_at: "2027-01-04T18:00:00Z" }
    workout = api(:post, "/workouts/start", body)
    assert_response :created
    assert_equal [ 80.0, nil ], workout["sets"].pluck("target_load_kg")

    assert_no_difference("Workout.count") { api(:post, "/workouts/start", body) }
    assert_response :ok
  end

  test "agents can read but not write workouts" do
    api(:get, "/workouts", token: api_token("agent"))
    assert_response :ok
    api(:put, "/workouts/#{@id}", @workout, token: api_token("agent"))
    assert_response :forbidden
    api(:post, "/workouts/start", { planned_workout_id: planned_workouts(:push_day).id }, token: api_token("agent"))
    assert_response :forbidden
  end
end
