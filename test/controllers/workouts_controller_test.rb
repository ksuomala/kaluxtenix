require "test_helper"

class WorkoutsControllerTest < ActionDispatch::IntegrationTest
  setup { sign_in_as users(:one) }

  test "starts a planned workout" do
    post workouts_path, params: { planned_workout_id: planned_workouts(:push_day).id }
    workout = users(:one).workouts.sole

    assert_redirected_to workout
    assert_equal planned_workouts(:push_day), workout.planned_workout
    assert_equal 2, workout.workout_sets.size
  end

  test "starts an empty workout" do
    post workouts_path
    follow_redirect!

    assert_response :success
    assert_empty users(:one).workouts.sole.workout_sets
  end

  test "starting again leads to the workout in progress" do
    planned = planned_workouts(:push_day)
    workout = planned.start_workout!

    assert_no_difference -> { Workout.count } do
      post workouts_path, params: { planned_workout_id: planned.id }
      assert_redirected_to workout
      assert_nil flash[:alert]

      post workouts_path
      assert_redirected_to workout
      assert_equal "Finish or discard this workout before you start another one.", flash[:alert]
    end
  end

  test "shows prefilled numbers and last time's, and saves nothing" do
    past = planned_workouts(:push_day).start_workout!(started_at: 2.days.ago)
    past.workout_sets.first.update!(load_kg: 77.5, reps: 6, completed_at: 2.days.ago)
    workout = planned_workouts(:push_day).start_workout!
    get workout_path(workout)

    assert_select ".log-set[aria-current=step][aria-label='Bench Press, set 1']" do
      assert_select ".log-previous", /77.5 kg\s+× 6/
      assert_select "input[name=load_kg][inputmode=decimal][value='80']"
      assert_select "input[name=reps][value='6']"
      assert_select "input[name=rpe]:not([value]), input[name=rpe][value='']"
    end
    assert_select ".log-set[aria-label='L-sit, set 1']" do
      assert_select ".log-previous", "First time"
      assert_select "input[name=load_kg][inputmode=text][value=BW]"
      assert_select "input[name=seconds][value='20']"
    end
    assert_equal [ nil, nil ], workout.workout_sets.reload.map(&:load_kg)
  end

  test "shows how a finished set differs from last time" do
    past = planned_workouts(:push_day).start_workout!(started_at: 2.days.ago)
    past.workout_sets.first.update!(load_kg: 77.5, reps: 7, completed_at: 2.days.ago)
    workout = planned_workouts(:push_day).start_workout!
    workout.workout_sets.first.update!(load_kg: 80, reps: 6, completed_at: Time.current)
    get workout_path(workout)

    assert_equal [ "+2.5 kg", "−1 rep" ], css_select(".log-set[data-done] .log-difference").map(&:text)
    assert_select ".bar-cell", "1 of 2 sets"
  end

  test "a finished workout says when it was" do
    workout = planned_workouts(:push_day).start_workout!(started_at: Time.utc(2027, 1, 4, 18, 4))
    workout.update!(finished_at: Time.utc(2027, 1, 4, 19, 9))
    get workout_path(workout)

    assert_select "main p", /Monday 4 January 2027, 18:04,\s+65 minutes/
    assert_select ".log-set[aria-current]", 0
  end

  test "gives the page the latest state of the workout" do
    workout = planned_workouts(:push_day).start_workout!
    get workout_path(workout), as: :json

    assert_equal JSON.parse(WorkoutLog.new(workout.reload).to_json), response.parsed_body
    assert_equal workout.cache_version, response.parsed_body["version"]
    assert_equal "no-store", response.headers["Cache-Control"]
  end

  test "finishing removes the unfinished sets, only the first time" do
    workout = planned_workouts(:push_day).start_workout!
    done, undone = workout.workout_sets.to_a
    done.update!(load_kg: 80, reps: 6, completed_at: Time.current)
    finished_at = 1.minute.from_now.iso8601(3)

    save workout, finished_at:, notes: "Good"
    assert_response :no_content
    assert_equal [ "Good", finished_at ], [ workout.reload.notes, workout.finished_at.iso8601(3) ]
    assert_equal [ done ], workout.workout_sets.to_a

    undone.reload.update!(deleted_at: nil)
    save workout, finished_at:, notes: nil
    assert_nil workout.reload.notes
    assert_equal [ done, undone ], workout.workout_sets.to_a

    save workout, notes: "Better"
    assert workout.reload.finished_at?

    save workout, finished_at: nil
    assert_nil workout.reload.finished_at
    assert_equal "Better", workout.notes
  end

  test "reports a workout that cannot be saved" do
    workout = planned_workouts(:push_day).start_workout!
    save workout, finished_at: 1.day.ago.iso8601

    assert_response :unprocessable_content
    assert_equal [ "finished_at" ], response.parsed_body.dig("error", "details").pluck("path")
    assert_equal 2, workout.workout_sets.reload.size
  end

  test "discards a workout" do
    workout = planned_workouts(:push_day).start_workout!
    delete workout_path(workout), headers: { "X-Version" => "20270101000000000000" }, as: :json
    assert_response :conflict
    assert_not workout.reload.deleted?

    delete workout_path(workout), headers: { "X-Version" => response.headers["X-Version"] }, as: :json
    assert_response :no_content
    assert workout.reload.deleted?
    assert_equal planned_workouts(:push_day), programs(:strength).next_workout
  end

  test "another user's records are not found" do
    sign_in_as users(:two)
    post workouts_path, params: { planned_workout_id: planned_workouts(:push_day).id }
    assert_response :not_found

    workout = planned_workouts(:push_day).start_workout!
    get workout_path(workout)
    assert_response :not_found

    patch workout_path(workout), params: { notes: "Mine" }, as: :json
    assert_response :not_found

    delete workout_path(workout), as: :json
    assert_response :not_found
  end

  private
    def save(workout, **changes)
      patch workout_path(workout), params: changes, headers: { "X-Version" => workout.reload.cache_version }, as: :json
    end
end
