require "test_helper"

class WeeksControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as users(:one)
    @program = programs(:strength)
  end

  test "adds a week and opens its first workout" do
    post program_weeks_path(@program)

    assert_redirected_to @program.planned_workouts.find_by!(week: 2)
  end

  test "adds an empty week after an empty one" do
    @program.update!(weeks: 2)
    post program_weeks_path(@program)

    assert_redirected_to program_path(@program, week: 3)
  end

  test "repeats the last planned week in the empty ones" do
    @program.update!(weeks: 3)
    get program_path(@program)
    assert_select "button", "Repeat week 1 in weeks 2 to 3"

    post fill_program_weeks_path(@program)
    assert_redirected_to @program.planned_workouts.find_by!(week: 2)
    assert_equal [ 1, 2, 3 ], @program.planned_workouts.pluck(:week)
  end

  test "removes a week, asking first when it has workouts" do
    @program.update!(weeks: 2)
    get program_path(@program)
    assert_select "form[action='#{program_week_path(@program, 1)}'][data-program-title-param]"
    assert_select "form[action='#{program_week_path(@program, 2)}']:not([data-program-title-param])"

    delete program_week_path(@program, 2)
    assert_redirected_to program_path(@program, week: 2)
    assert_equal 1, @program.reload.week_count

    follow_redirect!
    assert_select ".calendar-shown", /Week 1/
  end

  test "asks before removing an empty week makes later workouts move" do
    @program.update!(weeks: 3)
    @program.planned_workouts.create!(name: "Legs", week: 3, day: 1)
    get program_path(@program)

    assert_select "form[action='#{program_week_path(@program, 1)}']" do |form|
      assert_equal "This deletes 1 planned workout. Workouts you have logged stay in your log. Later weeks move one week earlier.",
        form.first["data-program-text-param"]
    end
    assert_select "form[action='#{program_week_path(@program, 2)}'][data-program-text-param='Later weeks move one week earlier.']"
    assert_select "form[action='#{program_week_path(@program, 3)}']" do |form|
      assert_equal "This deletes 1 planned workout. Workouts you have logged stay in your log.", form.first["data-program-text-param"]
    end
  end

  test "another user's program is not found" do
    sign_in_as users(:two)
    delete program_week_path(@program, 1)

    assert_response :not_found
    assert_equal 1, @program.planned_workouts.count
  end
end
