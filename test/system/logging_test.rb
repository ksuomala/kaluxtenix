require "application_system_test_case"
require_relative "../test_helpers/logging_test_helper"

class LoggingTest < ApplicationSystemTestCase
  include LoggingTestHelper

  setup do
    @planned = programs(:strength).planned_workouts.create!(name: "Upper A", week: 1, day: 1)
    planned_workouts(:push_day).soft_delete!
    plan :bench_press, set_type: "warmup", target_reps_min: 10, target_load_kg: 40, rest_seconds: 60
    2.times { plan :bench_press, target_reps_min: 6, target_reps_max: 8, target_load_kg: 80, target_rpe: 8, rest_seconds: 180 }
    2.times do
      plan :pull_up, superset_group: 1, target_reps_min: 5, target_load_kg: 10, rest_seconds: 0
      plan :l_sit, superset_group: 1, target_seconds: 20, rest_seconds: 90
    end
  end

  test "a planned workout with a superset, one tap per set" do
    log_last_time
    use_phone_screen
    sign_in_as users(:one)
    click_on "Start Upper A"

    assert_selector "h1", text: "Upper A"
    assert_current "Bench Press, warm-up 1"
    assert_field "Bench Press, warm-up 1, kg", with: "40"
    assert_field "Bench Press, set 1, kg", with: "80"
    assert_field "Bench Press, set 1, reps", with: "7"
    assert_field "Bench Press, set 1, RPE", with: ""
    assert_field "Pull-up, set 1, added kg", with: "+10"
    assert_field "L-sit, set 1, added kg", with: "BW"
    assert_field "L-sit, set 1, seconds", with: "18"

    finish "Bench Press, warm-up 1"
    assert_current "Bench Press, set 1"
    assert_resting "1:00"

    finish "Bench Press, set 1"
    assert_resting "3:00"
    assert_selector "[aria-label='Bench Press, set 1']", text: "+2.5 kg"

    finish "Bench Press, set 2"
    finish "Pull-up, set 1"
    assert_no_selector "[role=timer]"
    assert_current "L-sit, set 1"

    finish "L-sit, set 1"
    assert_resting "1:30"
    assert_current "Pull-up, set 2"

    finish "Pull-up, set 2"
    finish "L-sit, set 2"
    assert_text "7 of 7 sets"
    assert_no_selector "[role=timer]"

    click_on "Finish workout"
    assert_text "Workout finished"
    assert_saved

    workout = users(:one).workouts.order(:started_at).last
    assert workout.finished_at?
    assert_equal [ [ 40, 10, nil ], [ 80, 7, nil ], [ 80, 6, nil ], [ 10, 5, nil ], [ nil, nil, 18 ], [ 10, 5, nil ], [ nil, nil, 20 ] ],
      workout.workout_sets.map { |set| [ set.load_kg, set.reps, set.seconds ] }
    assert workout.workout_sets.all?(&:completed_at?)
    assert workout.workout_sets.none?(&:rpe?)

    click_on "Log"
    assert_text "All workouts of Strength are done."
    assert_selector "h2", text: "Recent workouts"
  end

  test "typing numbers, moving on with Enter" do
    start_workout
    click_field "Bench Press, warm-up 1, kg"
    send_keys "42,5", :enter, "8", :enter, "6.5", :enter

    assert_selector "[aria-label='Bench Press, warm-up 1'][data-done]"
    assert_field "Bench Press, warm-up 1, kg", with: "42.5"
    assert_equal "Bench Press, set 1, kg", focused

    send_keys :enter, :enter, :enter
    assert_current "Bench Press, set 2"

    click_field "Pull-up, set 1, added kg"
    send_keys "-15", :enter
    assert_field "Pull-up, set 1, added kg", with: "−15"
    assert_equal "Pull-up, set 1, reps", focused

    assert_saved
    warmup, first, _, pull_up = @workout.workout_sets.reload.to_a
    assert_equal [ 42.5, 8, 6.5 ], warmup.values_at(:load_kg, :reps, :rpe)
    assert_equal [ 80, 6, nil ], first.values_at(:load_kg, :reps, :rpe)
    assert first.completed_at?
    assert_equal [ -15, nil, nil ], pull_up.values_at(:load_kg, :reps, :completed_at)
  end

  test "the right keyboard opens for each field" do
    start_workout

    assert_equal "decimal", find_field("Bench Press, set 1, kg")["inputmode"]
    assert_equal "text", find_field("Pull-up, set 1, added kg")["inputmode"]
    assert_equal "text", find_field("L-sit, set 1, added kg")["inputmode"]
    assert_equal "numeric", find_field("L-sit, set 1, seconds")["inputmode"]
  end

  test "a reload in the middle keeps everything" do
    start_workout
    finish "Bench Press, warm-up 1"
    type "Bench Press, set 2, kg", "85"
    fill_in "Workout note", with: "Slept badly"
    find("h1").click
    assert_saved
    visit current_path

    assert_text "1 of 7 sets"
    assert_current "Bench Press, set 1"
    assert_field "Bench Press, set 2, kg", with: "85"
    assert_field "Workout note", with: "Slept badly"
    assert_resting "1:00"
    assert_not @workout.workout_sets.third.completed_at?
  end

  test "sets finished offline are saved when the connection is back" do
    start_workout
    go_offline
    finish "Bench Press, warm-up 1"
    assert_status "Offline, 1 set waiting"
    type "Bench Press, set 1, reps", "9"
    finish "Bench Press, set 1"
    finish "Bench Press, set 2"
    undo "Bench Press, warm-up 1"
    click_on "Add round"
    assert_status "Offline, 5 sets waiting"
    assert_equal 0, finished_sets.size

    go_online
    assert_saved
    assert_equal [ 9, 6 ], finished_sets.map(&:reps)
    assert_equal %w[ Bench\ Press Bench\ Press Bench\ Press Pull-up L-sit Pull-up L-sit Pull-up L-sit ],
      @workout.workout_sets.reload.map { |set| set.exercise.name }
  end

  test "what the server has not got yet is still there after a reload" do
    start_workout
    block_saving
    type "Bench Press, warm-up 1, kg", "45"
    finish "Bench Press, warm-up 1"
    remove_set "Bench Press, set 2"
    click_on "Add round"
    assert_status "Offline, 4 sets waiting"
    visit root_path

    assert_text "1 of 8 sets"
    assert_field "Bench Press, warm-up 1, kg", with: "45"
    assert_no_field "Bench Press, set 2, kg"
    assert_field "L-sit, set 3, seconds", with: "20"
    assert_status "Offline, 4 sets waiting"
    assert_empty finished_sets

    unblock_saving
    visit current_path
    assert_saved
    assert_equal [ 45 ], finished_sets.map(&:load_kg)
    assert_equal 8, @workout.workout_sets.reload.size
  end

  test "finishing the workout offline is kept too" do
    start_workout
    block_saving
    finish "Bench Press, warm-up 1"
    click_on "Finish workout"
    assert_text "6 sets are not done."
    click_on "Finish anyway"
    assert_text "Workout finished"
    visit root_path

    assert_selector "main p", text: @workout.started_at.strftime("%A")
    assert_no_field "Bench Press, set 1, kg"

    unblock_saving
    visit current_path
    assert_saved
    assert @workout.reload.finished_at?
    assert_equal 1, @workout.workout_sets.size
  end

  test "a rejected value says why at its set and does not hold up the others" do
    start_workout
    type "Bench Press, warm-up 1, RPE", "11"
    finish "Bench Press, warm-up 1"
    finish "Bench Press, set 1"

    within("[aria-label='Bench Press, warm-up 1']") { assert_selector "[role=alert]", text: "RPE must be from 1 to 10." }
    assert_status "1 set not saved"
    wait_until { finished_sets.size == 1 }

    visit current_path
    assert_field "Bench Press, warm-up 1, RPE", with: "11"
    assert_selector "[role=alert]", text: "RPE must be from 1 to 10."

    visit programs_path
    click_on "Log"
    type "Bench Press, warm-up 1, RPE", "7"
    assert_no_selector "[role=alert]"
    assert_saved
    assert_equal [ 7, nil ], finished_sets.map(&:rpe)
  end

  test "a set that was rejected is not lost when the workout is finished" do
    start_workout
    type "Bench Press, warm-up 1, RPE", "11"
    finish "Bench Press, warm-up 1"
    finish "Bench Press, set 1"
    click_on "Finish workout"
    click_on "Finish anyway"
    wait_until { @workout.reload.finished_at? }
    visit root_path

    click_on "Open the workout with unsaved changes"
    assert_selector "[role=alert]", text: "RPE must be from 1 to 10."
    type "Bench Press, warm-up 1, RPE", "7"
    assert_saved
    assert_equal [ 7, nil ], finished_sets.map(&:rpe)
  end

  test "starting without a connection says so" do
    sign_in_as users(:one)
    go_offline
    click_on "Start Upper A"

    assert_selector "[role=alert]", text: "No connection."
  end

  test "the Finish button moves on by keyboard" do
    start_workout
    execute_script "document.querySelector('[aria-label=\"Finish Bench Press, warm-up 1\"]').focus()"
    send_keys :enter
    assert_current "Bench Press, set 1"
    assert_equal "Finish Bench Press, set 1", focused
  end

  test "an expired sign-in keeps the sets and comes back here" do
    start_workout
    browser.manage.delete_all_cookies
    finish "Bench Press, warm-up 1"
    assert_status "Signed out, 1 set waiting."
    click_on "Sign in"

    fill_in "Email address", with: users(:one).email_address
    fill_in "Password", with: "password"
    click_on "Sign in"

    assert_text "1 of 7 sets"
    assert_current_path workout_path(@workout)
    assert_saved
    assert_equal 1, finished_sets.size
  end

  test "saving goes on when the browser's session ended but the sign-in did not" do
    start_workout
    assert browser.manage.cookie_named("_kaluxtenix_session")
    browser.manage.delete_cookie "_kaluxtenix_session"
    finish "Bench Press, warm-up 1"

    assert_saved
    assert_equal 1, finished_sets.size
  end

  test "an empty workout with an exercise created on the spot" do
    sign_in_as users(:one)
    click_on "Start empty workout"
    assert_text "No exercises yet."
    click_on "Add exercise"
    fill_in "Search", with: "Nordic curl"
    click_on "Create “Nordic curl”"
    choose "Bodyweight", allow_label_click: true
    click_on "Create exercise"

    assert_current "Nordic curl, set 1"
    assert_text "First time"
    click_on "Finish Nordic curl, set 1"
    assert_selector "[role=alert]", text: "Enter reps first."
    assert_equal "Nordic curl, set 1, reps", focused

    send_keys "6", :enter, :enter
    assert_text "1 of 1 set"
    assert_resting "2:00"
    click_on "Add set"
    assert_current "Nordic curl, set 2"
    assert_field "Nordic curl, set 2, reps", with: "6"
    finish "Nordic curl, set 2"
    click_on "Finish workout"
    assert_text "Workout finished"
    assert_saved

    workout = users(:one).workouts.sole
    assert_equal [ [ "Nordic curl", 6 ] ] * 2, workout.workout_sets.map { |set| [ set.exercise.name, set.reps ] }
  end

  test "an exercise added on the way shows last time's numbers" do
    log_last_time
    sign_in_as users(:one)
    click_on "Start empty workout"
    click_on "Add exercise"
    click_on "Bench Press"

    assert_selector "[aria-label='Bench Press, set 1']", text: /77.5 kg\s+× 7/
    assert_field "Bench Press, set 1, kg", with: "77.5"
  end

  test "sets can be finished, corrected and undone in any order" do
    start_workout
    finish "L-sit, set 2"
    assert_current "Bench Press, warm-up 1"
    click_on "Go to Pull-up, set 1, first time"
    assert_current "Pull-up, set 1"

    type "L-sit, set 2, seconds", "25"
    assert_saved
    assert_equal [ 25 ], finished_sets.map(&:seconds)

    undo "L-sit, set 2"
    assert_field "L-sit, set 2, seconds", with: "25"
    assert_saved
    assert_empty finished_sets
  end

  test "set types, removing sets and exercises, and the exercise's note" do
    start_workout
    click_on "Options for Bench Press, set 1"
    click_on "Warm-up"
    assert_field "Bench Press, warm-up 2, kg"
    assert_field "Bench Press, set 1, kg"
    remove_set "Bench Press, warm-up 2"
    assert_text "0 of 6 sets"

    click_on "More for Bench Press"
    fill_in "Note for this exercise, shown in every workout", with: "Seat 4"
    within("dialog[open]") { click_on "Close" }
    assert_selector "[aria-label='Bench Press']", text: "Seat 4"

    finish "Pull-up, set 1"
    click_on "More for Pull-up + L-sit"
    all("dialog[open] section").first.click_on "Remove exercise"
    assert_text "Pull-up has 1 finished set."
    click_on "Remove Pull-up"
    assert_selector "h2", text: "L-sit"
    assert_text "0 of 4 sets"

    assert_saved
    assert_equal [ "Bench Press", "Bench Press", "L-sit", "L-sit" ], @workout.workout_sets.reload.map { |set| set.exercise.name }
    assert_equal "Seat 4", exercises(:bench_press).reload.notes
  end

  test "the rest can be changed and skipped, and says when it is over" do
    start_workout
    finish "Bench Press, warm-up 1"
    click_on "Lengthen rest by 15 seconds"
    assert_resting "1:15"
    click_on "Skip rest"
    assert_text "Next: Bench Press, set 1"

    click_on "Start rest"
    assert_resting "1:00"
    4.times { click_on "Shorten rest by 15 seconds" }
    assert_text "Rest over"

    finish "Bench Press, set 1"
    assert_no_text "Rest over"
  end

  test "finishing with sets left asks first and can be taken back" do
    start_workout
    finish "Bench Press, warm-up 1"
    click_on "Finish workout"
    click_on "Keep logging"
    assert_text "1 of 7 sets"

    click_on "Finish workout"
    click_on "Finish anyway"
    assert_text "Workout finished"
    assert_saved
    assert_equal 1, @workout.workout_sets.reload.size

    click_on "Reopen workout"
    assert_text "1 of 7 sets"
    assert_current "Bench Press, set 1"
    assert_saved
    assert_equal 7, @workout.workout_sets.reload.size
    assert_nil @workout.reload.finished_at
  end

  test "discarding asks first" do
    start_workout
    finish "Bench Press, warm-up 1"
    click_on "Discard workout"
    assert_text "1 finished set will be deleted."
    click_on "Keep logging"
    assert_not @workout.reload.deleted?

    click_on "Discard workout"
    within("dialog[open]") { click_on "Discard workout" }
    assert_button "Start Upper A"
    assert @workout.reload.deleted?
  end

  test "a finished workout can be opened and corrected" do
    log_last_time
    workout = users(:one).workouts.sole
    sign_in_as users(:one)
    click_on workout.name
    assert_text workout.started_at.strftime("%A %-d %B %Y")
    assert_no_selector "[aria-current=step]"

    type "Bench Press, set 1, reps", "8"
    within("section", text: "Bench Press") { click_on "Add set" }
    finish "Bench Press, set 3"
    assert_no_selector "[role=timer]"
    assert_saved

    sets = workout.workout_sets.reload.select { |set| set.exercise == exercises(:bench_press) }
    assert_equal [ 8, 6, 6 ], sets.map(&:reps)
    assert_equal workout.finished_at.to_i, sets.last.completed_at.to_i
  end

  test "the browser shows sets the way the server rendered them" do
    log_last_time
    plan :bench_press, set_type: "drop", target_reps_min: 12, target_load_kg: 62.5
    plan :pull_up, target_reps_min: 1, target_load_kg: -20
    plan :pull_up, target_reps_min: 3, target_rpe: 8.5
    start_workout
    sets = @workout.workout_sets.to_a
    sets.first.update!(load_kg: 40, reps: 10, completed_at: 3.minutes.ago)
    sets.second.update!(load_kg: 76.25, reps: 8, rpe: 9.5, completed_at: 2.minutes.ago)
    sets[4].update!(load_kg: 2.5, seconds: 17, completed_at: 1.minute.ago)
    sets.third.update!(load_kg: 81)

    [ @workout, users(:one).workouts.find_by!(name: "Last time") ].each do |workout|
      visit workout_path(workout)
      assert_selector ".log-set"
      server, browser = evaluate_async_script(<<~JS)
        const [done] = arguments
        const describe = (root) => [...root.querySelectorAll(".log-blocks *, .log-blocks, main > p")].map((element) => [
          element.className, element.hidden, element.disabled, element.style.cssText, element.value,
          ...[...element.attributes].filter(({ name }) => name.startsWith("aria-") || name.startsWith("data-")).map(({ name, value }) => `${name}=${value}`).sort(),
          element.children.length ? "" : element.textContent.trim()
        ].join(" | "))
        fetch(location.href).then((response) => response.text())
          .then((html) => done([describe(new DOMParser().parseFromString(html, "text/html")), describe(document)]))
      JS
      assert_operator server.size, :>, 50
      assert_equal server, browser
    end
  end

  test "nothing goes over the edge on a phone" do
    log_last_time
    use_phone_screen
    start_workout
    finish "Bench Press, warm-up 1"

    assert_operator evaluate_script("document.documentElement.scrollWidth"), :<=, 390
    overflowing = evaluate_script("[...document.querySelectorAll('.log-set *')].filter((element) => element.scrollWidth > element.clientWidth + 1 && getComputedStyle(element).display !== 'inline').length")
    assert_equal 0, overflowing
  end
end
