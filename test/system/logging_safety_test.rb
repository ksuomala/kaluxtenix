require "application_system_test_case"
require_relative "../test_helpers/logging_test_helper"

class LoggingSafetyTest < ApplicationSystemTestCase
  include LoggingTestHelper

  setup do
    @planned = programs(:strength).planned_workouts.create!(name: "Upper A", week: 1, day: 1)
    planned_workouts(:push_day).soft_delete!
    3.times { plan :bench_press, target_reps_min: 6, target_load_kg: 80, rest_seconds: 180 }
    plan :l_sit, target_seconds: 20, rest_seconds: 90
  end

  test "a save that arrives after a newer one changes nothing" do
    start_workout
    lose_next_save
    finish "Bench Press, set 1"
    type "Bench Press, set 1, reps", "9"
    assert_saved

    assert_equal 409, deliver_lost_save
    assert_equal [ 9 ], finished_sets.map(&:reps)
  end

  test "a new set that arrives after it was removed does not come back" do
    start_workout
    lose_next_save
    add_set
    remove_set "Bench Press, set 4"
    assert_saved

    assert_equal 409, deliver_lost_save
    assert_equal 4, @workout.workout_sets.reload.size
  end

  test "a finish that arrives after the workout was reopened changes nothing" do
    start_workout
    finish "Bench Press, set 1"
    assert_saved
    lose_next_save
    finish_workout
    click_on "Reopen workout"
    assert_saved

    assert_equal 409, deliver_lost_save
    assert_nil @workout.reload.finished_at
    assert_equal 4, @workout.workout_sets.size
  end

  test "a discard that arrives after logging went on changes nothing" do
    start_workout
    lose_next_save
    discard_workout
    assert_status "No connection. The workout is not discarded, try again."
    finish "Bench Press, set 1"
    assert_saved

    assert_equal 409, deliver_lost_save
    assert_not @workout.reload.deleted?
  end

  test "a save whose answer got lost is repeated without doubling the set" do
    start_workout
    lose_next_answer
    add_set
    assert_status "Offline, 1 set waiting"

    assert_saved
    assert_equal 5, @workout.workout_sets.reload.size
  end

  test "a set the server fails on does not hold up the others" do
    start_workout
    fail_saves_of @workout.workout_sets.first
    finish "Bench Press, set 1"
    finish "Bench Press, set 2"
    wait_until { finished_sets.size == 1 }
    assert_status "Not saved yet, 1 set waiting"

    execute_script "window.fetch = window.realFetch"
    retry_saving
    assert_saved
    assert_equal 2, finished_sets.size
  end

  test "a page that is behind changes only what was changed on it" do
    start_workout
    in_new_window do
      open_workout
      finish "Bench Press, set 1"
      assert_saved
    end
    @workout.workout_sets.first.update!(reps: 12)

    type "Bench Press, set 1, RPE", "8"
    assert_saved
    assert_equal [ [ 12, 8 ] ], finished_sets.map { |set| set.values_at(:reps, :rpe) }
  end

  test "another tab follows, also without a connection" do
    start_workout
    in_new_window do
      open_workout
      finish "Bench Press, set 1"
      add_set
      assert_saved
    end

    assert_text "1 of 5 sets"
    assert_current "Bench Press, set 2"
    in_new_window do
      open_workout
      block_saving
      finish "Bench Press, set 2"
    end
    assert_selector "[aria-label='Bench Press, set 2'][data-done]"
    unblock_saving
  end

  test "a note written on a page that is behind does not reopen the workout" do
    start_workout
    @workout.workout_sets.first.update!(reps: 6, load_kg: 80, completed_at: Time.current)
    @workout.remove_unfinished_sets
    @workout.update!(finished_at: 1.minute.from_now)
    write_note "Slept badly"

    assert_saved
    assert @workout.reload.finished_at?
    assert_equal "Slept badly", @workout.notes
    assert_text "1 set"
    assert_no_field "Bench Press, set 2, kg"
  end

  test "changes made through the API show up after the next save, and stay" do
    start_workout
    token = users(:one).api_tokens.create!(name: "Agent", scopes: ApiToken::PRESETS.fetch("full"))
    document = api_request(token, :get)
    document["sets"][1]["target_load_kg"] = 85
    document["sets"][2]["reps"] = 5
    document["sets"] << { "exercise_id" => exercises(:pull_up).id, "target_reps_min" => 5 }
    api_request(token, :put, document.slice("name", "started_at", "notes").merge(
      "sets" => document["sets"].map { |set| set.except("exercise_name") }
    ))

    finish "Bench Press, set 1"
    assert_field "Bench Press, set 2, kg", with: "85"
    assert_field "Bench Press, set 3, reps", with: "5"
    assert_field "Pull-up, set 1, added kg"
    assert_saved
    assert_equal [ 80, 85, 80, nil, nil ], @workout.workout_sets.reload.map(&:target_load_kg)

    cursor = api_request(token, :get, path: "/api/v1/changes")["cursor"]
    finish "Bench Press, set 2"
    assert_saved
    change = api_request(token, :get, path: "/api/v1/changes?cursor=#{cursor}")["changes"].sole
    assert_equal [ @workout.id, 2 ], [ change["id"], change["data"]["sets"].count { |set| set["completed_at"] } ]
  end

  test "a new set stays at its place when a page that does not know it saves" do
    start_workout
    @workout.workout_sets.create!(exercise: exercises(:bench_press), position: 3)
    @workout.workout_sets.find_by!(exercise: exercises(:l_sit)).update!(position: 4)
    type "Bench Press, set 1, RPE", "8"
    add_set
    assert_saved

    assert_equal [ "Bench Press" ] * 5 + [ "L-sit" ], @workout.workout_sets.reload.map { |set| set.exercise.name }
  end

  test "coming back to the page shows what changed elsewhere" do
    start_workout
    @workout.workout_sets.first.update!(reps: 4, load_kg: 80, completed_at: Time.current)
    come_back

    assert_text "1 of 4 sets"
    assert_field "Bench Press, set 1, reps", with: "4"
    assert_current "Bench Press, set 2"
  end

  test "a field that was visited but not changed does not undo a change made elsewhere" do
    start_workout
    click_field "Bench Press, set 1, kg"
    @workout.workout_sets.first.update!(load_kg: 90)
    come_back
    assert_field "Bench Press, set 1, kg", with: "90"
    send_keys :tab, :tab, :tab
    finish "Bench Press, set 2"

    assert_saved
    assert_equal [ 90, 80 ], @workout.workout_sets.reload.first(2).map(&:load_kg)
  end

  test "the menu of a set that is removed elsewhere closes" do
    start_workout
    click_on "Options for Bench Press, set 2"
    @workout.workout_sets.first.update!(reps: 5)
    come_back
    assert_field "Bench Press, set 1, reps", with: "5"
    assert_selector "dialog[open]"

    @workout.workout_sets.second.soft_delete!
    come_back
    assert_no_selector "dialog[open]"
    assert_text "0 of 3 sets"
  end

  test "typing goes on while a change made elsewhere comes in" do
    start_workout
    click_field "Bench Press, set 1, kg"
    send_keys "85"
    @workout.workout_sets.second.update!(target_load_kg: 90)
    come_back
    assert_field "Bench Press, set 2, kg", with: "90"
    send_keys ".5", :tab

    assert_field "Bench Press, set 1, kg", with: "85.5"
    assert_saved
    assert_equal 85.5, @workout.workout_sets.reload.first.load_kg
  end

  test "a workout deleted elsewhere is said to be, and what waited for it is dropped" do
    start_workout
    @workout.soft_delete!
    finish "Bench Press, set 1"
    assert_selector "[role=alert]", text: "Not saved: this workout has been deleted."

    click_on "Log"
    assert_button "Start Upper A"
    assert_saved
  end

  test "a page rendered before the latest save does not show the state before it" do
    start_workout
    slowly_answered = ->(*, payload) { sleep 1.5 if payload[:controller] == "LogController" }
    ActiveSupport::Notifications.subscribed(slowly_answered, "process_action.action_controller") do
      click_on "Log"
      sleep 0.3
      finish "Bench Press, set 1"
      wait_until { finished_sets.one? }
      assert_current_path root_path
    end

    assert_text "1 of 4 sets"
    assert_selector "[aria-label='Bench Press, set 1'][data-done]"
  end

  test "what waits is saved from other pages too" do
    start_workout
    block_saving
    finish "Bench Press, set 1"
    unblock_saving
    visit programs_path

    wait_until { finished_sets.one? }
  end

  test "saving goes on after the browser's session ended, with the errors of production" do
    Rails.application.env_config["action_dispatch.show_detailed_exceptions"] = false
    start_workout
    browser.manage.delete_cookie "_kaluxtenix_session"
    finish "Bench Press, set 1"

    assert_saved
    assert_equal 1, finished_sets.size
  ensure
    Rails.application.env_config["action_dispatch.show_detailed_exceptions"] = true
  end

  test "what one user left behind is not sent as another, and waits for them" do
    start_workout
    in_new_window do
      visit programs_path
      click_on "Sign out"
      sign_in_as users(:two)
    end
    finish "Bench Press, set 1"
    assert_status "Signed out, 1 set waiting."
    visit root_path
    assert_text "You have no active program."
    assert_no_link "Open the workout with unsaved changes"
    assert_empty finished_sets

    visit programs_path
    click_on "Sign out"
    sign_in_as users(:one)
    assert_text "1 of 4 sets"
    assert_saved
    assert_equal 1, finished_sets.size
  end

  test "a full storage does not stop logging" do
    start_workout
    execute_script "Storage.prototype.setItem = () => { throw new DOMException('Full', 'QuotaExceededError') }"
    finish "Bench Press, set 1"
    assert_resting "3:00"
    wait_until { finished_sets.one? }

    go_offline
    finish "Bench Press, set 2"
    assert_status "Offline, 1 set waiting. Keep this page open"
    go_online
    wait_until { finished_sets.size == 2 }
    assert_no_selector ".log-status"
  end

  test "blocked storage does not stop logging" do
    start_workout
    script = devtools "Page.addScriptToEvaluateOnNewDocument", source: <<~JS
      Object.defineProperty(window, "localStorage", { get() { throw new DOMException("Blocked", "SecurityError") } })
    JS
    open_workout
    assert_equal "SecurityError", evaluate_script("(() => { try { return localStorage.length } catch (error) { return error.name } })()")
    finish "Bench Press, set 1"
    wait_until { finished_sets.one? }

    assert_resting "3:00"
  ensure
    devtools "Page.removeScriptToEvaluateOnNewDocument", identifier: script["identifier"]
  end

  test "a link without a connection does not lead away from the workout" do
    start_workout
    go_offline
    click_on "Program"

    assert_status "No connection. You can go on logging here."
    finish "Bench Press, set 1"
    go_online
    assert_saved
    assert_equal 1, finished_sets.size
    click_on "Program"
    assert_selector "h1", text: "Strength"
  end

  test "a double tap finishes the workout without reopening it" do
    @planned.planned_sets.offset(1).each(&:soft_delete!)
    use_phone_screen
    start_workout
    finish "Bench Press, set 1"
    find_button("Finish workout").double_click

    assert_text "Workout finished"
    assert_saved
    assert @workout.reload.finished_at?
  end

  test "a double tap adds one set" do
    start_workout
    first(:button, "Add set").double_click

    assert_text "0 of 5 sets"
    assert_saved
    assert_equal 5, @workout.workout_sets.reload.size
  end

  test "typing is kept when the page is left with the back button" do
    @workout = @planned.start_workout!
    sign_in_as users(:one)
    visit programs_path
    click_on "Log"
    assert_listening
    find_field("Workout note").click
    send_keys "Slept badly"
    go_back
    assert_selector "h1", text: "Programs"

    go_forward
    assert_field "Workout note", with: "Slept badly"
    assert_saved
    assert_equal "Slept badly", @workout.reload.notes
  end

  test "a rest does not grow when the clock goes back" do
    start_workout
    finish "Bench Press, set 1"
    execute_script "const now = Date.now; Date.now = () => now() - 3_600_000"
    sleep 0.5

    assert_match(/Rest\s+(3:00|2:5\d)\s+of\s+3:00/, find("[role=timer]").text)
  end

  test "sets finished after the clock went back are saved too" do
    start_workout
    block_saving
    finish "Bench Press, set 1"
    execute_script "const now = Date.now; Date.now = () => now() - 3_600_000"
    finish "Bench Press, set 2"
    finish_workout
    unblock_saving
    retry_saving

    assert_saved
    assert_equal 2, finished_sets.size
    assert_equal 2, @workout.workout_sets.reload.size
    assert @workout.reload.finished_at?
  end

  test "reopening works when the finish overtook a set that still waited" do
    start_workout
    fail_saves_of @workout.workout_sets.first
    finish "Bench Press, set 1"
    finish "Bench Press, set 2"
    wait_until { finished_sets.one? }
    finish_workout
    wait_until { @workout.reload.finished_at? }
    come_back
    execute_script "window.fetch = window.realFetch"

    click_on "Reopen workout"
    assert_text "2 of 4 sets"
    assert_current "Bench Press, set 3"
    retry_saving
    assert_saved
    assert_equal [ true, true, false, false ], @workout.workout_sets.reload.map(&:completed_at?)
    assert_nil @workout.reload.finished_at
  end

  test "a set that is added and removed offline leaves nothing behind" do
    start_workout
    page_errors
    block_saving
    add_set
    remove_set "Bench Press, set 4"
    assert_text "0 of 4 sets"
    unblock_saving
    retry_saving

    assert_saved
    assert_equal 4, @workout.workout_sets.reload.size
    assert_empty page_errors
  end

  test "discarding also drops what waits" do
    start_workout
    finish "Bench Press, set 1"
    type "Bench Press, set 1, RPE", "11"
    assert_status "1 set not saved"
    discard_workout

    assert_button "Start Upper A"
    assert @workout.reload.deleted?
    assert_saved
  end

  test "text from the user stays text" do
    code = %(<img src=x onerror="window.hacked = true">"'</textarea><script>window.hacked = true</script>)
    exercises(:bench_press).update!(name: code, notes: code)
    @planned.update!(name: code, notes: code)
    @workout = @planned.start_workout!
    @workout.update!(notes: code)
    sign_in_as users(:one)
    open_workout
    assert_selector "h1", text: code
    assert_field "Workout note", with: code

    click_on "Finish #{code}, set 1"
    assert_text "1 of 4 sets"
    add_set
    click_on "Options for #{code}, set 2"
    within("dialog[open]") { click_on "Close" }
    click_on "More for #{code}"
    within("dialog[open]") { click_on "Remove exercise" }
    assert_text "#{code} has 1 finished set."
    click_on "Keep it"
    click_on "Add exercise"
    fill_in "Search", with: code
    within("dialog[open]") { find("li button", text: code).click }
    assert_saved
    finish_workout
    click_on "Program"
    click_on "Log"
    assert_selector "h2", text: "Recent workouts"
    assert_text code

    assert_nil evaluate_script("window.hacked")
  end

  private
    def come_back
      execute_script "document.dispatchEvent(new Event('visibilitychange'))"
    end

    def retry_saving
      execute_script "dispatchEvent(new Event('online'))"
    end

    def add_set
      first(:button, "Add set").click
    end

    def finish_workout
      click_on "Finish workout"
      click_on "Finish anyway"
      assert_button "Reopen workout"
    end

    def discard_workout
      click_on "Discard workout"
      within("dialog[open]") { click_on "Discard workout" }
    end

    def write_note(text)
      fill_in "Workout note", with: text
      find("h1").click
    end

    def in_new_window(&)
      window = open_new_window
      within_window(window, &)
    ensure
      window.close
    end

    # As when a request leaves the phone but reaches the server only after the browser gave up on it.
    def lose_next_save
      replace_fetch <<~JS
        window.fetch = window.realFetch
        window.deliver = () => window.realFetch(url, { ...options, signal: undefined })
        throw new DOMException("Too late", "TimeoutError")
      JS
    end

    def deliver_lost_save
      evaluate_async_script("window.deliver().then((response) => arguments[0](response.status))")
    end

    def lose_next_answer
      replace_fetch <<~JS
        window.fetch = window.realFetch
        await window.realFetch(url, options)
        throw new TypeError("Failed to fetch")
      JS
    end

    def fail_saves_of(set)
      replace_fetch %(return url.endsWith("#{set.id}") ? new Response("", { status: 500 }) : window.realFetch(url, options))
    end

    def replace_fetch(body)
      execute_script <<~JS
        window.realFetch = window.fetch
        window.fetch = async (url, options) => {
          if (options.method === "GET") return window.realFetch(url, options)
          #{body}
        }
      JS
    end

    # Reading empties the list, which otherwise goes on from one test to the next.
    def page_errors
      browser.logs.get(:browser).map(&:message).grep(/TypeError/)
    end

    def api_request(token, method, body = nil, path: "/api/v1/workouts/#{@workout.id}")
      server = page.server
      request = Net::HTTP.const_get(method.capitalize).new(path, "Authorization" => "Bearer #{token.plaintext}", "Content-Type" => "application/json")
      request.body = body.to_json if body
      response = Net::HTTP.start(server.host, server.port) { |http| http.request(request) }
      assert_kind_of Net::HTTPSuccess, response, response.body
      JSON.parse(response.body)
    end
end
