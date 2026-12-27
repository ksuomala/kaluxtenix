require "test_helper"

class Api::V1::ProgramsControllerTest < ActionDispatch::IntegrationTest
  test "an agent can create a whole program in one request" do
    program = api(:post, "/programs", {
      name: "Block 2", active: true, starts_on: "2027-01-04",
      workouts: [
        { name: "Pull", week: 1, day: 1, sets: [ { exercise_id: exercises(:pull_up).id, target_reps_min: 5, target_reps_max: 8, target_load_kg: 10 } ] },
        { name: "Skills", week: 1, day: 3, sets: [ { exercise_id: exercises(:l_sit).id, target_seconds: 20 }, { exercise_id: exercises(:l_sit).id, target_seconds: 20 } ] }
      ]
    }, token: api_token("agent"))

    assert_response :created
    assert_equal [ "Pull", "Skills" ], program["workouts"].pluck("name")
    assert_equal [ 1, 2 ], program["workouts"].map { |workout| workout["sets"].size }
    assert_not programs(:strength).reload.active?
    assert_equal [ "Block 2", "Strength" ], api(:get, "/programs")["data"].pluck("name")
  end

  test "a failed activation leaves the current program active" do
    api(:post, "/programs", { name: "", active: true })

    assert_response :unprocessable_content
    assert programs(:strength).reload.active?
  end

  test "reports the path of a deeply nested problem" do
    error = api(:patch, "/programs/#{programs(:strength).id}", {
      workouts: [ { name: "Push", sets: [ { exercise_id: exercises(:bench_press).id }, { exercise_id: SecureRandom.uuid } ] } ]
    })["error"]

    assert_equal [ "workouts[0].sets[1].exercise" ], error["details"].pluck("path")
    assert_not planned_workouts(:push_day).reload.deleted?
  end

  test "planned workouts can be added, changed and deleted one at a time" do
    workout = api(:post, "/programs/#{programs(:strength).id}/planned_workouts", { name: "Pull day", week: 1, day: 3 })
    assert_response :created

    workout = api(:patch, "/planned_workouts/#{workout["id"]}", { sets: [ { exercise_id: exercises(:pull_up).id, target_reps_min: 5 } ] })
    assert_equal [ "Pull-up" ], workout["sets"].pluck("exercise_name")

    api(:delete, "/planned_workouts/#{workout["id"]}")
    assert_response :no_content
    api(:get, "/planned_workouts/#{workout["id"]}")
    assert_response :gone
    assert_equal [ "Push day" ], api(:get, "/programs/#{programs(:strength).id}")["workouts"].pluck("name")
  end

  test "another user's programs are out of reach" do
    program = users(:two).programs.create!(name: "Theirs")

    api(:post, "/programs/#{program.id}/planned_workouts", { name: "Mine now" })
    assert_response :not_found
  end

  test "deletes a program" do
    api(:delete, "/programs/#{programs(:strength).id}")

    assert_response :no_content
    assert_empty api(:get, "/programs")["data"]
  end
end
