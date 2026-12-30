require "test_helper"

class WorkoutExercisesControllerTest < ActionDispatch::IntegrationTest
  setup { sign_in_as users(:one) }

  test "gives last time's sets of an exercise that is not in the workout yet" do
    past = users(:one).workouts.create!(name: "Earlier", started_at: 2.days.ago)
    past.workout_sets.create!(exercise: exercises(:pull_up), position: 0, load_kg: 10, reps: 6, completed_at: 2.days.ago)
    get workout_exercise_path(planned_workouts(:push_day).start_workout!, exercises(:pull_up)), as: :json

    assert_equal(
      { "name" => "Pull-up", "tracking_type" => "bodyweight", "notes" => nil,
        "previous" => { "warmup" => [], "other" => [ { "load_kg" => 10.0, "reps" => 6, "seconds" => nil } ] } },
      response.parsed_body
    )
  end

  test "another user's exercise is not found" do
    get workout_exercise_path(planned_workouts(:push_day).start_workout!, exercises(:other_users_squat)), as: :json

    assert_response :not_found
  end
end
