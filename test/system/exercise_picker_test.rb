require "application_system_test_case"

class ExercisePickerTest < ApplicationSystemTestCase
  setup do
    @workout = users(:one).workouts.create!(name: "Evening", started_at: Time.current)
    sign_in_as users(:one)
    visit workout_path(@workout)
    execute_script "addEventListener('exercise-picker:chosen', (event) => window.chosen = event.detail)"
  end

  test "finds an exercise and announces the choice" do
    open_picker
    assert_equal [ "Bench Press", "L-sit", "Pull-up" ], options

    fill_in "Search", with: "pull up"
    assert_equal [ "Pull-up" ], options
    assert_no_button "Create"

    click_on "Pull-up"
    assert_no_selector "dialog[open]"
    assert_equal({ "id" => exercises(:pull_up).id, "name" => "Pull-up", "trackingType" => "bodyweight" }, chosen)
  end

  test "works by keyboard" do
    open_picker
    send_keys "bench", :enter, :enter

    assert_no_selector "dialog[open]"
    assert_equal "Bench Press", chosen["name"]
  end

  test "creates an exercise when nothing matches, and offers it from then on" do
    open_picker
    fill_in "Search", with: "Nordic curl"
    assert_empty options
    click_on "Create “Nordic curl”"

    assert_field "Name", with: "Nordic curl"
    choose "Bodyweight", allow_label_click: true
    fill_in "Main muscle, optional", with: "hamstrings"
    click_on "Create exercise"

    assert_no_selector "dialog[open]"
    exercise = users(:one).exercises.find_by!(name: "Nordic curl")
    assert_equal({ "id" => exercise.id, "name" => "Nordic curl", "trackingType" => "bodyweight" }, chosen)

    open_picker
    assert_equal [ "Bench Press", "L-sit", "Nordic curl", "Pull-up" ], options
  end

  test "shows why an exercise cannot be created and keeps the form" do
    open_picker
    fill_in "Search", with: "Row"
    click_on "Create “Row”"
    fill_in "Name", with: "Bench press"
    choose "Weighted", allow_label_click: true
    click_on "Create exercise"

    assert_selector "[role=alert]", text: "Name has already been taken."
    assert_field "Name", with: "Bench press"
  end

  test "says so when the connection drops" do
    open_picker
    fill_in "Search", with: "Row"
    click_on "Create “Row”"
    choose "Weighted", allow_label_click: true
    execute_script "window.fetch = () => Promise.reject(new TypeError('offline'))"
    click_on "Create exercise"

    assert_selector "[role=alert]", text: "No connection."
    assert_button "Create exercise", disabled: false
  end

  test "fills the screen on a phone" do
    use_phone_screen
    open_picker

    assert_equal [ 390, 844 ], evaluate_script("(({ width, height }) => [width, height])(document.querySelector('#exercise-picker').getBoundingClientRect())")
  end

  private
    def open_picker
      assert_selector "#exercise-picker", visible: :all
      execute_script "Stimulus.getControllerForElementAndIdentifier(document.querySelector('#exercise-picker'), 'exercise-picker').open()"
      assert_selector "dialog[open]"
    end

    def options
      all("#exercise-picker li").map { |item| item.find("span", match: :first).text }
    end

    def chosen
      evaluate_script("window.chosen")
    end
end
