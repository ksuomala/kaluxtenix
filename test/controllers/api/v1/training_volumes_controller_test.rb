require "test_helper"

class Api::V1::TrainingVolumesControllerTest < ActionDispatch::IntegrationTest
  setup do
    exercises(:pull_up).update!(primary_muscle: "back", secondary_muscles: %w[ biceps ])
    users(:one).body_weights.create!(measured_on: "2027-01-01", weight_kg: 80)
  end

  test "counts body weight and leaves out warm-ups" do
    log "2027-01-05T18:00:00Z", reps: 5, load_kg: 10
    log "2027-01-05T18:00:00Z", reps: 5, set_type: "warmup"

    weeks = api(:get, "/training_volume?from=2027-01-06&to=2027-01-12")["data"]
    assert_equal [ "2027-01-04", "2027-01-11" ], weeks.pluck("week_start")
    assert_equal [
      { "name" => "back", "sets" => 1, "secondary_sets" => 0, "volume_kg" => 450.0 },
      { "name" => "biceps", "sets" => 0, "secondary_sets" => 1, "volume_kg" => 0.0 }
    ], weeks.first["muscles"]
    assert_empty weeks.last["muscles"]
  end

  test "weeks follow the user's time zone" do
    log "2027-01-10T23:00:00Z", reps: 5
    path = "/training_volume?from=2027-01-04&to=2027-01-17"
    assert_equal [ 2, 0 ], api(:get, path)["data"].map { |week| week["muscles"].size }

    api(:patch, "/me", { time_zone: "Europe/Helsinki" })
    assert_equal [ 0, 2 ], api(:get, path)["data"].map { |week| week["muscles"].size }
  end

  test "rejects a backwards or huge period" do
    [ "from=2027-02-01&to=2027-01-01", "from=2000-01-01" ].each do |query|
      api(:get, "/training_volume?#{query}")
      assert_response :bad_request
    end
  end

  private
    def log(started_at, **set)
      workout = users(:one).workouts.create!(name: "W", started_at:)
      workout.workout_sets.create!(exercise: exercises(:pull_up), position: 0, completed_at: started_at, **set)
    end
end
