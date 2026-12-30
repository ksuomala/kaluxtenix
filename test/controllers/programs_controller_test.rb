require "test_helper"

class ProgramsControllerTest < ActionDispatch::IntegrationTest
  setup { sign_in_as users(:one) }

  test "lists the user's programs and a way to sign out" do
    users(:one).programs.create!(name: "Hypertrophy")
    get programs_path

    assert_select "a[href='#{program_path(programs(:strength))}']", /Strength\s+Active, 1 week/
    assert_select "button[aria-label='Make Hypertrophy active']"
    assert_select "button[aria-label='Make Strength active']", false
    assert_select "footer button", "Sign out"
  end

  test "opens on the first workout that is not done" do
    get program_path(programs(:strength))

    assert_select "h1", "Strength"
    assert_select ".calendar a[aria-current]", /Push day/
    assert_select ".plan input[value='Push day']"
    assert_select "input[aria-label='Bench Press, reps'][value='5–8']"
    assert_select "input[aria-label='Bench Press, load in kg'][value='80 kg']"
    assert_select "input[aria-label='L-sit, seconds'][value='20 s']"
  end

  test "marks the current week and done workouts" do
    programs(:strength).update!(starts_on: Date.current, weeks: 2)
    planned_workouts(:push_day).start_workout!(started_at: 1.hour.ago).update!(finished_at: Time.current)
    get program_path(programs(:strength))

    assert_select "th.calendar-now", /Week 1/
    assert_select ".calendar a[aria-label$=', done']", 1
    assert_select ".plan", /Choose a workout/
  end

  test "lists workouts without a week or day under the calendar" do
    programs(:strength).planned_workouts.create!(name: "Whenever")
    programs(:strength).planned_workouts.create!(name: "Weekend", week: 1)
    get program_path(programs(:strength))

    assert_equal [ "Weekend Week 1", "Whenever No day" ], css_select(".calendar-elsewhere a").map { |link| link.text.squish }
  end

  test "the Program tab opens the active program, or else the list" do
    get root_path
    assert_select "nav a[href='#{program_path(programs(:strength))}']", "Program"

    get program_path(programs(:strength))
    assert_select "a[href='#{programs_path}']", "All programs"

    programs(:strength).update!(active: false)
    get root_path
    assert_select "nav a[href='#{programs_path}']", "Program"
  end

  test "creates a program that is active when no other is" do
    programs(:strength).soft_delete!
    get new_program_path
    assert_select "input[name='program[starts_on]'][value='#{Date.current.next_week}']"

    post programs_path, params: { program: { name: "Hypertrophy", starts_on: "2027-01-04", weeks: "4" } }
    program = users(:one).programs.find_by!(name: "Hypertrophy")
    assert_redirected_to program
    assert_equal [ Date.new(2027, 1, 4), 4, true ], program.values_at(:starts_on, :weeks, :active)

    get program_path(program)
    assert_select "tbody tr", 4
    assert_select ".calendar-add", 28
  end

  test "a new program does not take over from the active one" do
    post programs_path, params: { program: { name: "Templates", starts_on: "", weeks: "1" } }

    program = users(:one).programs.find_by!(name: "Templates")
    assert_nil program.starts_on
    assert_not program.active?
    assert programs(:strength).reload.active?
  end

  test "shows problems at the fields and keeps what was typed" do
    assert_no_difference -> { Program.count } do
      post programs_path, params: { program: { name: " ", starts_on: "", weeks: "many" } }
    end

    assert_response :unprocessable_content
    assert_select "#name-problem", "Name can't be blank."
    assert_select "#weeks-problem", "Type a number from 1 to 52."
    assert_select "input[name='program[weeks]'][value='many'][aria-invalid]"
  end

  test "changes the name and start" do
    get edit_program_path(programs(:strength))
    assert_response :success

    patch program_path(programs(:strength)), params: { program: { name: "Power", starts_on: "2027-01-04" } }
    assert_redirected_to programs(:strength)
    assert_equal [ "Power", Date.new(2027, 1, 4), true ], programs(:strength).reload.values_at(:name, :starts_on, :active)

    patch program_path(programs(:strength)), params: { program: { name: "" } }
    assert_response :unprocessable_content
  end

  test "making a program active deactivates the other" do
    program = users(:one).programs.create!(name: "Hypertrophy")
    patch program_path(program), params: { program: { active: "true" } }

    assert_redirected_to program
    assert program.reload.active?
    assert_not programs(:strength).reload.active?
  end

  test "deletes a program and keeps its logged workouts" do
    workout = planned_workouts(:push_day).start_workout!
    delete program_path(programs(:strength))

    assert_redirected_to programs_path
    assert programs(:strength).reload.deleted?
    assert_not workout.reload.deleted?
  end

  test "another user's program is not found" do
    sign_in_as users(:two)

    [ [ :get, program_path(programs(:strength)) ], [ :get, edit_program_path(programs(:strength)) ],
      [ :patch, program_path(programs(:strength)) ], [ :delete, program_path(programs(:strength)) ] ].each do |method, path|
      public_send(method, path, params: ({ program: { name: "Mine" } } if method == :patch))
      assert_response :not_found
    end
    assert_equal "Strength", programs(:strength).reload.name
  end
end
