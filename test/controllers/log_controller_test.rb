require "test_helper"

class LogControllerTest < ActionDispatch::IntegrationTest
  test "requires signing in" do
    get root_path

    assert_redirected_to new_session_path
  end

  test "offers the next planned workout" do
    sign_in_as users(:one)
    get root_path

    assert_select "h2", "Push day"
    assert_select "form[action='#{workouts_path}'] input[value='#{planned_workouts(:push_day).id}']"
    assert_select ".nav a[aria-current]", "Log"
  end

  test "offers to create a program when there is none" do
    sign_in_as users(:two)
    get root_path

    assert_select "a[href='#{new_program_path}']", "Create a program"
    assert_select "button", "Start empty workout"
    assert_select "h2", text: "Recent workouts", count: 0
  end

  test "points to the programs when none is active, and to the active one when all is done" do
    sign_in_as users(:one)
    planned_workouts(:push_day).start_workout!.update!(finished_at: 1.hour.from_now)
    get root_path
    assert_select "p", "All workouts of Strength are done."

    programs(:strength).update!(active: false)
    get root_path
    assert_select "a[href='#{programs_path}']", "Go to programs"
  end

  test "lists the rest of this week, with a way to open what is done" do
    programs(:strength).update!(starts_on: Date.new(2027, 1, 4))
    legs = programs(:strength).planned_workouts.create!(name: "Legs", week: 1, day: 3)
    programs(:strength).planned_workouts.create!(name: "Next week", week: 2, day: 1)
    pull = programs(:strength).planned_workouts.create!(name: "Pull", week: 1, day: 5)
    done = pull.start_workout!(started_at: Time.utc(2027, 1, 4, 8)).tap { |workout| workout.update!(finished_at: Time.utc(2027, 1, 4, 9)) }
    sign_in_as users(:one)
    travel_to(Time.utc(2027, 1, 4, 12)) { get root_path }

    assert_select "section[aria-label='Next workout'] .muted", "Today"
    assert_select ".log-planned", 2
    assert_select ".log-planned", /Legs\s+Wed 6 Jan/
    assert_select ".log-planned input[value='#{legs.id}']"
    assert_select ".log-planned a[href='#{workout_path(done)}']"
  end

  test "lists the five latest workouts" do
    sign_in_as users(:one)
    7.times { |days| users(:one).workouts.create!(name: "Workout #{days}", started_at: days.days.ago, finished_at: days.days.ago) }
    get root_path

    assert_equal (0..4).map { |days| "Workout #{days}" }, css_select(".log-recent > span:first-child").map { |name| name.text.strip }
  end

  test "shows the workout in progress" do
    planned_workouts(:push_day).start_workout!
    sign_in_as users(:one)
    get root_path

    assert_select "h1", "Push day"
    assert_select "section h2", "Bench Press"
    assert_equal "no-store", response.headers["Cache-Control"]
  end

  test "dates follow the user's time zone" do
    users(:one).update!(time_zone: "Asia/Tokyo")
    sign_in_as users(:one)

    travel_to Time.utc(2027, 1, 4, 20) do
      get root_path
    end

    assert_select ".bar-cell", "Tuesday 5 January"
  end
end
