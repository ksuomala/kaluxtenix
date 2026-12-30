require "application_system_test_case"

class ProgramsTest < ApplicationSystemTestCase
  setup do
    @program = programs(:strength)
    @program.update!(starts_on: "2027-01-04")
    @workout = planned_workouts(:push_day)
    sign_in_as users(:one)
  end

  test "creates a program from nothing with a superset and repeated weeks" do
    click_on "Program"
    click_on "All programs"
    click_on "New program"
    fill_in "Name", with: "Spring block"
    fill_in "Weeks", with: "4"
    click_on "Create program"
    assert_selector ".calendar tbody tr", count: 4

    first(:link, "Add workout, Week 1, Monday", exact: false).click
    assert_selector ".plan-name input:focus"
    send_keys "Upper A", :enter
    choose_exercise "Bench Press"
    send_keys "4", :enter, "6-8", :enter, "82,5", :enter, "8", :enter, "180", :enter
    assert_equal "Add exercise", evaluate_script("document.activeElement.textContent")
    add_exercise "Pull-up", sets: "3", reps: "5", "added load in kg": "+10"
    add_exercise "L-sit", sets: "3", seconds: "20", rest: "90"
    within_exercise("Pull-up") { click_on "Superset with next" }
    assert_text "Superset, alternate each set"
    click_on "Save workout"
    assert_text "Workout saved"

    first(:link, "Add workout, Week 1, Wednesday", exact: false).click
    assert_selector ".plan-name input:focus"
    fill_in "Name", with: "Lower"
    add_exercise "Bench Press", sets: "2", reps: "5", "load in kg": "100"
    click_on "Save workout"
    assert_text "Workout saved"

    click_on "Repeat week 1 in weeks 2 to 4"
    assert_selector ".calendar-workout", count: 8
    assert_field "Name", with: "Upper A"

    workouts = users(:one).programs.find_by!(name: "Spring block").planned_workouts
    assert_equal (1..4).flat_map { |week| [ [ week, 1, "Upper A" ], [ week, 3, "Lower" ] ] }, workouts.pluck(:week, :day, :name)
    upper = workouts.select { |workout| workout.name == "Upper A" }.map { |workout| workout.planned_sets.map { |set| set.copyable_attributes } }
    assert_equal 1, upper.uniq.size
    assert_equal [ [ "Bench Press", nil ] ] * 4 + [ [ "Pull-up", 1 ] ] * 3 + [ [ "L-sit", 1 ] ] * 3,
      upper.first.map { |set| [ set[:exercise].name, set["superset_group"] ] }
    assert_equal [ 6, 8, 82.5, 8, 180 ],
      upper.first.first.values_at("target_reps_min", "target_reps_max", "target_load_kg", "target_rpe", "rest_seconds")
  end

  test "changing the loads of one week leaves the others alone" do
    @program.add_week!
    @program.add_week!
    second = @program.planned_workouts.find_by!(week: 2)
    before = targets_by_week

    open_editor
    find(:link, "Push day, Week 2", exact: false).click
    assert_field "Week", with: "2"
    fill_in "Bench Press, load in kg", with: "85"
    click_on "Save changes"
    assert_text "Workout saved"

    assert_selector ".calendar a[aria-current]", text: "85 kg"
    assert_selector ".calendar a", text: "80 kg", count: 2
    assert_equal before.except(2), targets_by_week.except(2)
    assert_equal [ 85, nil ], second.reload.planned_sets.map(&:target_load_kg)
  end

  test "sets that differ survive an unrelated edit unchanged" do
    @workout.planned_sets.each(&:soft_delete!)
    [
      { set_type: "warmup", target_reps_max: 10, target_load_kg: 40 },
      { target_reps_min: 5, target_reps_max: 5, target_load_kg: 82.25, target_rpe: 8.5 },
      { target_reps_min: 5, target_reps_max: 5, target_load_kg: 82.25, target_rpe: 8.5, target_seconds: 40 },
      { set_type: "drop", target_reps_min: 12, target_load_kg: 60, rest_seconds: 4_000 },
      { set_type: "failure", superset_group: 3, exercise: exercises(:pull_up) },
      { set_type: "failure", superset_group: 3, exercise: exercises(:l_sit), target_seconds: 20, target_load_kg: -5 },
      { set_type: "failure", superset_group: 3, exercise: exercises(:pull_up), target_load_kg: 0 },
      { set_type: "failure", superset_group: 3, exercise: exercises(:l_sit), target_seconds: 15, target_load_kg: -5 }
    ].each.with_index { |set, position| @workout.planned_sets.create!({ exercise: exercises(:bench_press), position: }.merge(set)) }
    @workout.update!(notes: "Written by an agent")
    before = stored_sets

    open_editor
    within_exercise("Bench Press") { assert_selector ".plan-fields", count: 4 }
    fill_in "Name", with: "Press day"
    fill_in "Bench Press, line 1, load in kg", with: "42,5"
    click_on "Save changes"
    assert_text "Workout saved"

    assert_equal [ "Press day", "Written by an agent" ], @workout.reload.values_at(:name, :notes)
    before.first["target_load_kg"] = 42.5
    assert_equal before, stored_sets
  end

  test "says at the field what cannot be read, and saves nothing until it is fixed" do
    open_editor

    {
      "Bench Press, sets" => [ "none", "Type how many sets, like 3." ],
      "Bench Press, reps" => [ "a few", "Type reps like 8 or 6-8." ],
      "Bench Press, load in kg" => [ "-20", "This load cannot be negative." ],
      "Bench Press, RPE" => [ "11", "Type an RPE from 1 to 10." ],
      "Bench Press, rest" => [ "3:75", "Type rest like 3:00 or 180." ],
      "L-sit, seconds" => [ "8-10", "Type a time like 20 or 1:30." ],
      "L-sit, added load in kg, negative is assistance" => [ "heavy", "Type added kg like +10, assistance like -15, or BW." ]
    }.each do |field, (typed, problem)|
      before = find_field(field).value
      fill_in field, with: "#{typed}\t"
      assert_selector ".plan-problem", text: problem, exact_text: true
      assert_equal "true", find_field(field)["aria-invalid"]
      fill_in field, with: "#{before}\t"
      assert_no_selector ".plan-problem"
    end

    fill_in "Name", with: " "
    fill_in "Bench Press, rest", with: "long"
    click_on "Save changes"
    assert_text "Name the workout."
    assert_text "Type rest like 3:00 or 180."
    assert_text "Nothing is saved yet. Check the marked fields."
    assert_equal "Push day", @workout.reload.name

    fill_in "Name", with: "Press day"
    fill_in "Bench Press, rest", with: ""
    click_on "Save changes"
    assert_text "Workout saved"
    assert_equal [ "Press day", nil ], [ @workout.reload.name, planned_sets(:bench).reload.rest_seconds ]
  end

  test "understands the usual ways to write targets" do
    open_editor

    {
      "Bench Press, reps" => { "6-8" => "6–8", "6–8" => "6–8", "8 - 6" => "6–8", "8" => "8", "8 reps" => "8" },
      "Bench Press, load in kg" => { "82,5" => "82.5 kg", "82.5 kg" => "82.5 kg", "100kg" => "100 kg", "0" => "0 kg" },
      "Bench Press, RPE" => { "7,5" => "7.5", "8" => "8" },
      "Bench Press, rest" => { "3:00" => "3:00", "180" => "3:00", "2" => "2:00", "90 s" => "1:30", "0" => "0:00" },
      "L-sit, seconds" => { "60" => "60 s", "1:30" => "90 s", "25 s" => "25 s" },
      "L-sit, added load in kg, negative is assistance" =>
        { "+10" => "+10 kg", "10" => "+10 kg", "-15" => "−15 kg", "−2,5" => "−2.5 kg", "bw" => "BW", "0" => "BW", "BW+5" => "+5 kg" }
    }.each do |field, examples|
      examples.each do |typed, tidy|
        fill_in field, with: "#{typed}\t"
        assert_field field, with: tidy
      end
    end
  end

  test "reorders, joins, splits and removes exercises" do
    open_editor
    add_exercise "Pull-up", sets: "2"
    assert_equal [ "Bench Press", "L-sit", "Pull-up" ], exercise_names

    within_exercise("Pull-up") do
      find_button("Move up").send_keys :enter
      assert_equal "Move up", evaluate_script("document.activeElement.ariaLabel")
      send_keys :enter
      assert_button "Move up", disabled: true
    end
    assert_equal [ "Pull-up", "Bench Press", "L-sit" ], exercise_names

    within_exercise("Bench Press") { click_on "Superset with next" }
    within_exercise("Pull-up") { click_on "Move down" }
    assert_equal [ "Bench Press", "L-sit", "Pull-up" ], exercise_names
    click_on "Save changes"
    assert_text "Workout saved"
    assert_equal [ [ "Bench Press", 1 ], [ "L-sit", 1 ], [ "Pull-up", nil ], [ "Pull-up", nil ] ], names_and_groups
    assert_equal planned_sets(:bench, :l_sit), @workout.planned_sets.first(2)

    click_on "Split superset"
    within_exercise("L-sit") { click_on "Remove" }
    click_on "Save changes"
    assert_no_text "Superset, alternate each set"
    assert_text "Workout saved"
    assert_equal [ [ "Bench Press", nil ], [ "Pull-up", nil ], [ "Pull-up", nil ] ], names_and_groups
  end

  test "adds warm-ups before the working sets and removes one again" do
    open_editor
    within_exercise("Bench Press") { click_on "Add warm-up" }
    assert_field "Bench Press, line 1, load in kg", with: ""
    assert_field "Bench Press, line 1, rest", with: ""
    send_keys "2", :enter, "8", :enter, "40", :enter
    within_exercise("Bench Press") { click_on "Add warm-up" }
    send_keys :enter, "3", :enter, "60", :enter
    click_on "Save changes"
    assert_text "Workout saved"
    assert_equal [ [ "warmup", 8, 40, nil ], [ "warmup", 8, 40, nil ], [ "warmup", 3, 60, nil ], [ "working", 5, 80, 180 ] ],
      @workout.reload.planned_sets.first(4).map { |set| set.values_at(:set_type, :target_reps_min, :target_load_kg, :rest_seconds) }

    within_exercise("Bench Press") { first(:button, "Remove these sets").click }
    assert_field "Bench Press, line 1, load in kg", with: "60 kg"
    click_on "Save changes"
    assert_no_field "Bench Press, line 3, load in kg"
    assert_text "Workout saved"
    assert_equal [ 60, 80 ], @workout.reload.planned_sets.first(2).map(&:target_load_kg)
    assert_equal planned_sets(:bench), @workout.planned_sets.second
  end

  test "other sets that become a warm-up move to the front" do
    open_editor
    within_exercise("Bench Press") { click_on "Add sets" }
    select "Warm-up", from: "Bench Press, line 2, kind of sets"
    fill_in "Bench Press, line 1, load in kg", with: "40"
    click_on "Save changes"
    assert_text "Workout saved"
    assert_equal [ [ "warmup", 40 ], [ "working", 80 ] ], @workout.reload.planned_sets.first(2).map { |set| [ set.set_type, set.target_load_kg ] }
    assert_equal planned_sets(:bench), @workout.planned_sets.second

    within_exercise("Bench Press") { first(:button, "Remove these sets").click }
    assert_field "Bench Press, load in kg", with: "80 kg"
    click_on "Save changes"
    assert_no_field "Bench Press, line 1, load in kg"
    assert_text "Workout saved"
    assert_equal planned_sets(:bench, :l_sit), @workout.reload.planned_sets.to_a
  end

  test "saved sets that become a warm-up move to the front" do
    drop = @workout.planned_sets.create!(exercise: exercises(:l_sit), superset_group: 1, set_type: "drop", target_seconds: 10, position: 2)
    open_editor
    select "Warm-up", from: "L-sit, line 2, kind of sets"
    click_on "Save changes"
    assert_text "Workout saved"

    assert_equal [ planned_sets(:bench), drop, planned_sets(:l_sit) ], @workout.reload.planned_sets.to_a
    assert drop.reload.warmup_set?
  end

  test "an exercise left alone by its superset partner is no longer in one" do
    planned_sets(:bench).update!(superset_group: 1)
    open_editor
    within_exercise("L-sit") { click_on "Remove" }
    click_on "Save changes"
    assert_text "Workout saved"

    assert_equal [ [ "Bench Press", nil ] ], names_and_groups
  end

  test "saving, thinking again about a question, and saving once more keeps every edit" do
    @program.update!(weeks: 2)
    open_editor
    fill_in "Bench Press, load in kg", with: "85"
    find("tbody tr:first-child").hover
    click_on "Remove week 1"
    within("dialog.ask") { click_on "Save changes" }
    within("dialog.ask") { click_on "Cancel" }
    assert_equal 85, planned_sets(:bench).reload.target_load_kg

    fill_in "Bench Press, load in kg", with: "87.5"
    add_exercise "Pull-up", sets: "2"
    click_on "Save changes"
    assert_text "Workout saved"
    assert_equal 87.5, planned_sets(:bench).reload.target_load_kg
    assert_equal 4, @workout.planned_sets.count
  end

  test "removing a workout does not ask to save it first" do
    open_editor
    fill_in "Bench Press, load in kg", with: "85"
    click_on "Remove workout"
    within("dialog.ask") do
      assert_text "Remove Push day?"
      click_on "Remove workout"
    end

    assert_no_selector ".calendar-workout"
    assert @workout.reload.deleted?
  end

  test "asks before unsaved changes are lost" do
    @program.add_week!
    visit program_path(@program)
    find(:link, "Push day, Week 2", exact: false).click
    assert_field "Week", with: "2"
    fill_in "Bench Press, load in kg", with: "90"

    find(:link, "Push day, Week 1", exact: false).click
    within("dialog.ask") { click_on "Keep editing" }
    assert_field "Bench Press, load in kg", with: "90 kg"

    page.go_back
    within("dialog.ask") { click_on "Keep editing" }
    assert_field "Week", with: "2"
    assert_field "Bench Press, load in kg", with: "90 kg"

    click_on "Copy to next week"
    within("dialog.ask") { click_on "Save changes" }
    assert_field "Week", with: "3"
    assert_equal [ 80, 90, 90 ], @program.reload.planned_workouts.map { |workout| workout.planned_sets.first.target_load_kg }

    fill_in "Bench Press, load in kg", with: "95"
    click_on "Weight"
    within("dialog.ask") { click_on "Discard" }
    assert_selector "h1", text: "Weight"
    assert_equal 90, @program.planned_workouts.last.planned_sets.first.target_load_kg
  end

  test "discarding brings back what was saved" do
    open_editor
    fill_in "Name", with: "Press day"
    within_exercise("L-sit") { click_on "Remove" }
    click_on "Discard"

    assert_field "Name", with: "Push day"
    assert_equal [ "Bench Press", "L-sit" ], exercise_names
    assert_no_button "Save changes"
  end

  test "keeps the edits when the connection drops" do
    open_editor
    fill_in "Name", with: "Press day"
    execute_script "window.realFetch = window.fetch; window.fetch = () => Promise.reject(new TypeError('offline'))"
    click_on "Save changes"
    assert_text "No connection. Your changes are not saved yet, try again."
    assert_selector ".plan-save button:focus", text: "Save changes"

    execute_script "window.fetch = window.realFetch"
    click_on "Save changes"
    assert_text "Workout saved"
    assert_equal "Press day", @workout.reload.name
  end

  test "takes no edits while another workout is loading, because they would be lost" do
    @program.add_week!
    open_editor
    assert field_reachable?("Bench Press, load in kg")
    emulate_network(offline: false, latency: 1_500)
    find(:link, "Push day, Week 2", exact: false).click
    assert_not field_reachable?("Bench Press, load in kg")

    assert_field "Week", with: "2"
    assert field_reachable?("Bench Press, load in kg")
  ensure
    go_online
  end

  test "the title scrolls away under the navigation" do
    open_editor
    execute_script("scrollTo(0, document.querySelector('h1').getBoundingClientRect().top - 10)")

    assert_equal "nav-brand", evaluate_script("document.elementFromPoint(60, 24).className")
  end

  test "says when another workout cannot be opened or copied without a connection" do
    @program.add_week!
    open_editor
    go_offline
    find(:link, "Push day, Week 2", exact: false).click
    within("dialog.ask") do
      assert_text "No connection"
      click_on "OK"
    end
    click_on "Copy to next week"
    within("dialog.ask") { click_on "Keep both" }
    within("dialog.ask") { click_on "OK" }
    assert_field "Week", with: "1"

    go_online
    find(:link, "Push day, Week 2", exact: false).click
    assert_field "Week", with: "2"
    assert_equal 2, @program.planned_workouts.count
  ensure
    go_online
  end

  test "does not overwrite what was changed somewhere else" do
    open_editor
    fill_in "Name", with: "Press day"
    travel(1.minute) { planned_sets(:bench).update!(target_load_kg: 100) }
    click_on "Save changes"
    assert_text "This workout was changed somewhere else after you opened it."

    click_on "Discard"
    assert_field "Bench Press, load in kg", with: "100 kg"
    assert_equal "Push day", @workout.reload.name
  end

  test "copies to an occupied day only after asking" do
    @program.add_week!
    open_editor
    fill_in "Name", with: "Press day"
    click_on "Save changes"
    assert_text "Workout saved"

    click_on "Copy to next week"
    within("dialog.ask") { click_on "Cancel" }
    assert_equal [ "Press day", "Push day" ], @program.reload.planned_workouts.pluck(:name)

    click_on "Copy to next week"
    within("dialog.ask") { click_on "Replace Push day" }
    assert_field "Week", with: "2"
    assert_equal [ [ 1, "Press day" ], [ 2, "Press day" ] ], @program.planned_workouts.pluck(:week, :name)

    within(".plan-copy") do
      select "Friday", from: "Day"
      click_on "Copy"
    end
    assert_selector ".calendar td:nth-child(6) .calendar-workout[aria-current]"
    assert_equal [ [ 1, 1 ], [ 2, 1 ], [ 2, 5 ] ], @program.planned_workouts.pluck(:week, :day)
  end

  test "copies a change to all later weeks at once" do
    @program.update!(weeks: 4)
    @program.fill_empty_weeks!
    open_editor
    add_exercise "Pull-up", sets: "3", reps: "8"
    click_on "Save changes"
    assert_text "Workout saved"

    within(".plan-copy") do
      select "Weeks 2 to 4", from: "Copy to week"
      select "Monday", from: "Day"
      click_on "Copy"
    end
    within("dialog.ask") do
      assert_text "Those days already have Push day"
      click_on "Replace Push day"
    end

    assert_selector ".calendar a", text: "Pull-up", count: 0
    assert_field "Week", with: "1"
    assert_selector ".calendar-workout", count: 4
    assert_equal [ [ 1, 5 ], [ 2, 5 ], [ 3, 5 ], [ 4, 5 ] ],
      @program.reload.planned_workouts.map { |workout| [ workout.week, workout.planned_sets.size ] }
  end

  test "asks before a week or workout with content is removed" do
    visit program_path(@program)
    click_on "Add week 2, same as week 1"
    assert_field "Week", with: "2"

    find("tbody tr:first-child").hover
    click_on "Remove week 1"
    within("dialog.ask") do
      assert_text "This deletes 1 planned workout."
      assert_text "Later weeks move one week earlier."
      click_on "Cancel"
    end
    click_on "Remove week 1"
    within("dialog.ask") { click_on "Remove week" }
    assert_selector ".calendar tbody tr", count: 1
    assert_selector ".calendar-workout", count: 1

    find(:link, "Push day", exact: false).click
    click_on "Remove workout"
    within("dialog.ask") { click_on "Remove workout" }
    assert_no_selector ".calendar-workout"
    assert_empty @program.planned_workouts
  end

  test "starts the workout from the editor" do
    open_editor
    click_on "Start this workout"

    assert_selector "h1", text: "Push day"
    assert_equal @workout, users(:one).workouts.sole.planned_workout
  end

  test "a superset with a warm-up logs the warm-up first and then alternates" do
    planned_sets(:bench).update!(superset_group: 1)
    @workout.planned_sets.create!(exercise: exercises(:bench_press), superset_group: 1, position: 2, target_reps_min: 5, target_load_kg: 80)
    @workout.planned_sets.create!(exercise: exercises(:l_sit), superset_group: 1, position: 3, target_seconds: 15)
    open_editor
    within_exercise("Bench Press") { click_on "Add warm-up" }
    click_on "Save changes"
    assert_text "Workout saved"
    click_on "Start this workout"

    expected = [ "Bench Press, warm-up 1", "Bench Press, set 1", "L-sit, set 1", "Bench Press, set 2", "L-sit, set 2" ]
    assert_selector "[aria-current=step][aria-label='Bench Press, warm-up 1']"
    assert_equal expected, rows_in_log

    click_on "Options for Bench Press, set 1 and L-sit, set 1"
    within("dialog[open]") { all(:button, "Warm-up").last.click }
    assert_selector "[aria-label='L-sit, warm-up 1']"
    assert_equal [ "Bench Press, warm-up 1", "L-sit, warm-up 1", "Bench Press, set 1", "L-sit, set 1", "Bench Press, set 2" ], rows_in_log
  end

  test "makes a program active and deletes one after asking" do
    users(:one).programs.create!(name: "Hypertrophy", weeks: 2)
    visit programs_path
    click_on "Make Hypertrophy active"
    assert_selector "h1", text: "Hypertrophy"

    click_on "All programs"
    click_on "Delete Strength"
    within("dialog.ask") { click_on "Cancel" }
    assert_link "Strength", exact: false
    click_on "Delete Strength"
    within("dialog.ask") { click_on "Delete program" }
    assert_no_link "Strength", exact: false
    assert_equal [ [ "Hypertrophy", true ] ], users(:one).programs.pluck(:name, :active)
  end

  test "works on a phone, one week at a time" do
    use_phone_screen
    @program.add_week!
    visit program_path(@program)
    assert_selector ".calendar tbody tr", count: 1
    assert_link "Add workout, Week 1", exact: false, count: 6

    click_on "Week 2", exact: false
    assert_link "Push day, Week 2", exact: false
    assert_no_link "Push day, Week 1", exact: false
    assert_no_sideways_scrolling

    find(:link, "Push day, Week 2", exact: false).click
    assert_field "Week", with: "2"
    assert_editor_on_screen
    fill_in "Bench Press, load in kg", with: "85"
    add_exercise "Pull-up", sets: "3", reps: "8"
    assert_no_sideways_scrolling
    click_on "Save changes"
    assert_text "Workout saved"

    click_on "Show calendar"
    assert_selector ".calendar a:focus", text: "Push day"
    Timeout.timeout(3) { sleep 0.05 until evaluate_script("scrollY").zero? }

    first, second = @program.planned_workouts.to_a
    assert_equal [ 80, 85 ], [ first, second ].map { |workout| workout.planned_sets.first.target_load_kg }
    assert_equal 5, second.planned_sets.size
  end

  test "a focused field on a phone is not under the save buttons" do
    use_phone_screen
    open_editor
    fill_in "Name", with: "Press day"
    within_exercise("Bench Press") { 4.times { click_on "Add sets" } }

    all(".plan-fields input").each do |field|
      field.execute_script("scrollBy(0, this.getBoundingClientRect().top - document.querySelector('.plan-save').getBoundingClientRect().top); this.focus()")
      assert evaluate_script("document.activeElement.getBoundingClientRect().bottom <= document.querySelector('.plan-save').getBoundingClientRect().top")
    end
  end

  private
    def go_offline = emulate_network(offline: true)
    def go_online = emulate_network(offline: false)

    def emulate_network(offline:, latency: 0)
      page.driver.browser.execute_cdp("Network.enable")
      page.driver.browser.execute_cdp("Network.emulateNetworkConditions", offline:, latency:, downloadThroughput: -1, uploadThroughput: -1)
    end

    def field_reachable?(label)
      find_field(label).evaluate_script(<<~JS)
        (() => {
          const { x, y, width, height } = this.getBoundingClientRect()
          return document.elementFromPoint(x + width / 2, y + height / 2) === this
        })()
      JS
    end

    # A click before the scripts are loaded does nothing.
    def open_editor
      visit planned_workout_path(@workout)
      assert_selector "[data-part=join][hidden]", visible: :all
    end

    def rows_in_log
      all("[data-log-target=set]").map { |row| row["aria-label"] }
    end

    def add_exercise(name, **fields)
      click_on "Add exercise"
      choose_exercise name
      fields.each { |label, value| fill_in "#{name}, #{label}", with: value, exact: false, match: :first }
    end

    def choose_exercise(name)
      within("#exercise-picker") do
        fill_in "Search", with: name
        find("li button", text: name).click
      end
      assert_selector ".plan-exercise[aria-label='#{name}'] input:focus"
    end

    def within_exercise(name, &)
      within(".plan-exercise[aria-label='#{name}']", &)
    end

    def exercise_names
      all(".plan-exercise h3").map(&:text)
    end

    def names_and_groups
      @workout.reload.planned_sets.map { |set| [ set.exercise.name, set.superset_group ] }
    end

    def stored_sets
      @workout.reload.planned_sets.map { |set| set.attributes.except("created_at", "updated_at") }
    end

    def targets_by_week
      @program.planned_workouts.reload.to_h { |workout| [ workout.week, stored_attributes(workout) ] }
    end

    def stored_attributes(workout)
      workout.planned_sets.reload.map(&:attributes)
    end

    def assert_no_sideways_scrolling
      assert_equal 390, evaluate_script("document.documentElement.scrollWidth")
    end

    def assert_editor_on_screen
      assert_selector ".plan:focus-within, .plan:focus"
      Timeout.timeout(3) { sleep 0.05 until evaluate_script("document.querySelector('.plan').getBoundingClientRect().top").between?(0, 200) }
    end
end
