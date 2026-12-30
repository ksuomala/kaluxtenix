# For system tests of the logging page. Needs a planned workout in @planned.
module LoggingTestHelper
  extend ActiveSupport::Concern

  included do
    teardown do
      go_online
      unblock_saving
    end
  end

  private
    def plan(exercise, **attributes)
      @planned.planned_sets.create!(exercise: exercises(exercise), position: @planned.planned_sets.count, **attributes)
    end

    def log_last_time
      workout = users(:one).workouts.create!(name: "Last time", started_at: 3.days.ago, finished_at: 3.days.ago + 1.hour)
      [ [ :bench_press, { load_kg: 77.5, reps: 7 } ], [ :bench_press, { load_kg: 77.5, reps: 6 } ], [ :l_sit, { seconds: 18 } ] ]
        .each_with_index do |(exercise, results), position|
          workout.workout_sets.create!(exercise: exercises(exercise), position:, completed_at: workout.started_at, **results)
        end
    end

    def start_workout
      @workout = @planned.start_workout!
      sign_in_as users(:one)
      open_workout
    end

    def open_workout
      visit workout_path(@workout)
      assert_selector "[aria-current=step]"
      assert_listening
    end

    # The server renders the whole page, so it can be found before it reacts, and Chrome drops clicks until it has painted.
    def assert_listening
      wait_until do
        evaluate_script(<<~JS)
          performance.getEntriesByName("first-contentful-paint").length > 0 &&
            !!window.Stimulus?.getControllerForElementAndIdentifier(document.querySelector("[data-controller=log]"), "log")
        JS
      end
    end

    # The page ignores a second tap at the same place within 400 ms.
    def finish(title)
      sleep 0.45
      click_on "Finish #{title}"
      assert_selector "[aria-label='#{title}'][data-done]"
    end

    def undo(title)
      sleep 0.45
      click_on "Undo #{title}"
      assert_no_selector "[aria-label='#{title}'][data-done]"
    end

    def click_field(label)
      find_field(label).click
    end

    def type(label, text)
      click_field label
      send_keys text, :tab
    end

    def remove_set(title)
      click_on "Options for #{title}"
      click_on "Remove set"
    end

    def finished_sets
      @workout.workout_sets.reload.select(&:completed_at?)
    end

    def focused
      evaluate_script("document.activeElement.getAttribute('aria-label')")
    end

    def assert_current(title)
      assert_selector "[aria-current=step]", count: 1
      assert_selector "[aria-current=step][aria-label='#{title}']"
    end

    def assert_resting(total)
      assert_selector "[role=timer]", text: /of\s+#{total}/
    end

    def assert_status(text)
      assert_selector ".log-status", text:
    end

    def assert_saved
      wait_until { evaluate_script("Object.keys(localStorage).every((key) => !key.startsWith('outbox:'))") }
      assert_no_selector ".log-status"
    end

    def wait_until
      deadline = Time.current + 5.seconds
      sleep 0.05 until (done = yield) || Time.current > deadline
      assert done
    end

    def go_offline = emulate_network(offline: true)
    def go_online = emulate_network(offline: false)

    def emulate_network(offline:)
      devtools "Network.enable"
      devtools "Network.emulateNetworkConditions", offline:, latency: 0, downloadThroughput: -1, uploadThroughput: -1
    end

    # Leaves the start page reachable, which shows the workout in progress.
    def block_saving = block_urls("*/workouts/*")
    def unblock_saving = block_urls

    def block_urls(*urls)
      devtools "Network.enable"
      devtools "Network.setBlockedURLs", urls:
    end

    def devtools(...)
      browser.execute_cdp(...)
    end

    def browser
      page.driver.browser
    end
end
