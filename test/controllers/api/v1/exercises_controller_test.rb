require "test_helper"

class Api::V1::ExercisesControllerTest < ActionDispatch::IntegrationTest
  test "creates, lists, updates and deletes" do
    exercise = api(:post, "/exercises", { name: "Dip", tracking_type: "bodyweight", primary_muscle: "Chest", secondary_muscles: [ "Triceps" ] })
    assert_response :created
    assert_equal [ "chest", [ "triceps" ] ], exercise.values_at("primary_muscle", "secondary_muscles")

    assert_equal "Ring Dip", api(:patch, "/exercises/#{exercise["id"]}", { name: "Ring Dip" })["name"]
    assert_equal [ "Bench Press", "L-sit", "Pull-up", "Ring Dip" ], api(:get, "/exercises")["data"].pluck("name")

    api(:delete, "/exercises/#{exercise["id"]}")
    api(:get, "/exercises/#{exercise["id"]}")
    assert_response :gone
  end

  test "rejects bad fields" do
    [ { tracking_type: "cardio" }, { secondary_muscles: nil }, { secondary_muscles: "chest" }, { name: "pull-up" } ].each do |change|
      api(:post, "/exercises", { name: "Dip", tracking_type: "bodyweight" }.merge(change))
      assert_response :unprocessable_content
    end
  end

  test "agents cannot write exercises" do
    api(:post, "/exercises", { name: "Dip", tracking_type: "bodyweight" }, token: api_token("agent"))

    assert_response :forbidden
  end

  test "history and records" do
    log "2027-01-01", :bench_press, [ 100, 1 ], [ 80, 6 ]
    log "2027-01-08", :bench_press, [ 90, 5 ], [ 200, 1, "warmup" ]
    path = "/exercises/#{exercises(:bench_press).id}"

    sessions = api(:get, "#{path}/history")["data"]
    assert_equal [ 450.0, 580.0 ], sessions.pluck("volume_kg")
    assert_equal [ 90.0, 200.0 ], sessions.first["sets"].pluck("load_kg")
    assert_equal 1, api(:get, "#{path}/history?limit=1")["data"].size
    assert_equal [ 580.0 ], api(:get, "#{path}/history?before=2027-01-08T00:00:00Z")["data"].pluck("volume_kg")

    records = api(:get, "#{path}/records")
    assert_equal [ 100.0, 105.0, 6.0, nil, 580.0 ], records.values.map { |record| record&.fetch("value") }
  end

  test "records are empty without training" do
    assert_equal [ nil ], api(:get, "/exercises/#{exercises(:l_sit).id}/records").values.uniq
  end

  private
    def log(date, exercise, *sets)
      workout = users(:one).workouts.create!(name: "W", started_at: "#{date}T18:00:00Z")
      sets.each_with_index do |(load_kg, reps, set_type), position|
        workout.workout_sets.create!(exercise: exercises(exercise), position:, load_kg:, reps:, set_type: set_type || "working", completed_at: workout.started_at)
      end
    end
end
