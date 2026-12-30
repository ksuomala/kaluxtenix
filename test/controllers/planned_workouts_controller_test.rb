require "test_helper"

class PlannedWorkoutsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as users(:one)
    @workout = planned_workouts(:push_day)
  end

  test "shows the workout in its program" do
    get planned_workout_path(@workout)

    assert_select "h1", "Strength"
    assert_select "nav a[aria-current]", "Program"
    assert_select ".calendar a[aria-current]", /Push day/
    assert_select ".plan button", "Start this workout"
  end

  test "shows different sets of one exercise as separate lines" do
    [ [ "warmup", 40 ], [ "working", 82.5 ], [ "working", 82.5 ], [ "drop", 60 ] ].each.with_index(2) do |(set_type, load), position|
      @workout.planned_sets.create!(exercise: exercises(:pull_up), set_type:, target_load_kg: load, position:)
    end
    get planned_workout_path(@workout)

    values = css_select("[role=group][aria-label='Pull-up'] input[data-field=sets], [role=group][aria-label='Pull-up'] input[data-field=load]").map { |input| input["value"] }
    assert_equal [ "1", "+40 kg", "2", "+82.5 kg", "1", "+60 kg" ], values
  end

  test "a done workout is shown with its results and cannot be edited" do
    workout = @workout.start_workout!(started_at: 1.hour.ago)
    workout.workout_sets.first.update!(load_kg: 80, reps: 7, completed_at: 30.minutes.ago)
    workout.update!(finished_at: Time.current)
    get planned_workout_path(@workout)

    assert_select ".plan-results", "Done 80 kg × 7"
    assert_select ".plan-fields input:not([readonly])", false
    assert_select ".plan button", { text: "Add exercise", count: 0 }
    assert_select "a[href='#{workout_path(workout)}']", "Open the logged workout"
  end

  test "a workout in progress can be continued" do
    workout = @workout.start_workout!
    get planned_workout_path(@workout)

    assert_select "a[href='#{workout_path(workout)}']", "Continue this workout"
    assert_select ".plan button", { text: "Start this workout", count: 0 }
  end

  test "saves the whole workout and keeps the ids of its sets" do
    bench, l_sit = @workout.planned_sets.map { |set| ApiSerializer.planned_set(set).except(:exercise_name) }
    save sets: [ l_sit, bench.merge(target_load_kg: 85), bench.merge(id: nil) ]

    assert_response :success
    assert_equal planned_workout_path(@workout), response.headers["Location"]
    sets = @workout.reload.planned_sets
    assert_equal [ planned_sets(:l_sit), planned_sets(:bench) ], sets.first(2)
    assert_equal [ nil, 85, 80 ], sets.map(&:target_load_kg)
  end

  test "a moved workout comes last on its new day" do
    legs = programs(:strength).planned_workouts.create!(name: "Legs", week: 1, day: 3)
    save week: 1, day: 3
    assert_equal [ legs, @workout ], programs(:strength).planned_workouts.to_a

    assert_no_changes -> { @workout.reload.position } do
      save week: 1, day: 3, name: "Pull day"
    end
  end

  test "reports problems by path and saves nothing" do
    save name: "Pull day", sets: [ { exercise_id: exercises(:bench_press).id, target_rpe: 11 } ]

    assert_response :unprocessable_content
    assert_equal "sets[0].target_rpe", response.parsed_body.dig("error", "details", 0, "path")
    assert_equal "Push day", @workout.reload.name
    assert_equal 2, @workout.planned_sets.size
  end

  test "does not overwrite a change made somewhere else" do
    version = version_of(@workout)
    travel(1.minute) { planned_sets(:bench).update!(target_load_kg: 100) }
    save version:, sets: []

    assert_response :conflict
    assert_equal 2, @workout.planned_sets.count
  end

  test "tells the new version, so that saving again works" do
    version = version_of(@workout)
    save version:, name: "Pull day"
    save version: response.parsed_body["version"], name: "Leg day"

    assert_response :success
    assert_equal "Leg day", @workout.reload.name

    save version:, name: "Arm day"
    assert_response :conflict
  end

  test "a page from before the workout was done cannot change its plan" do
    @workout.start_workout!(started_at: 1.hour.ago).update!(finished_at: Time.current)
    save name: "Pull day", sets: []

    assert_response :conflict
    assert_equal [ "Push day", 2 ], [ @workout.reload.name, @workout.planned_sets.count ]
  end

  test "saving leaves started workouts alone" do
    workout = @workout.start_workout!
    save name: "Pull day", sets: []

    assert_response :success
    assert_equal "Push day", workout.reload.name
    assert_equal 2, workout.workout_sets.count
    assert_equal @workout, workout.planned_workout
  end

  test "adds a workout, once even when the request is repeated" do
    get new_program_planned_workout_path(programs(:strength), week: 1, day: 3)
    assert_select ".calendar [aria-current]", "New workout"

    body = { id: SecureRandom.uuid, version: nil, name: "Legs", week: 1, day: 3, sets: [ { exercise_id: exercises(:bench_press).id } ] }
    assert_difference -> { programs(:strength).planned_workouts.count }, 1 do
      2.times { post program_planned_workouts_path(programs(:strength)), params: body, as: :json }
    end

    assert_response :created
    assert_equal planned_workout_path(body[:id]), response.headers["Location"]
    assert_equal [ 3, 1 ], PlannedWorkout.find(body[:id]).values_at(:day, :position)
  end

  test "copies a workout" do
    post copy_planned_workout_path(@workout), params: { week: 2, day: 5, replace: "false" }
    copy = programs(:strength).planned_workouts.find_by!(week: 2)

    assert_redirected_to copy
    assert_equal 5, copy.day
  end

  test "copies a workout to the later weeks and stays on it" do
    programs(:strength).update!(weeks: 4)
    get planned_workout_path(@workout)
    assert_select ".plan-copy option[value=later]", "Weeks 2 to 4"

    post copy_planned_workout_path(@workout), params: { week: "later", day: 1, replace: "true" }
    assert_redirected_to @workout
    assert_equal [ 1, 2, 3, 4 ], programs(:strength).planned_workouts.pluck(:week)

    get planned_workout_path(programs(:strength).planned_workouts.last)
    assert_select ".plan-copy option[value=later]", false
  end

  test "a workout without a week or day can be given one, but need not" do
    @workout.update!(week: nil, day: nil)
    get planned_workout_path(@workout)

    assert_equal [ "No week", "Week 1" ], css_select("[data-planned-workout-target=week] option").map(&:text)
    assert_select "[data-planned-workout-target=day] option[value='']", "No day"

    save week: nil, day: nil, name: "Whenever"
    assert_equal [ nil, nil, "Whenever" ], @workout.reload.values_at(:week, :day, :name)
  end

  test "a workout in a week far away opens and can be saved" do
    @workout.update!(week: 2_000_000_000)
    get planned_workout_path(@workout)

    assert_select "tbody tr", 52
    assert_select ".calendar-elsewhere a[aria-current]", /Push day.*Week 2000000000, Monday/m
    assert_select "[data-planned-workout-target=week] option[selected][value='2000000000']"
  end

  test "sets of a superset keep their stored order in the editor" do
    planned_sets(:bench).update!(superset_group: 1)
    @workout.planned_sets.create!(exercise: exercises(:bench_press), superset_group: 1, set_type: "warmup", position: 2)
    get planned_workout_path(@workout)

    assert_equal @workout.planned_sets.ids, JSON.parse(css_select(".plan-block").first["data-set-ids"])
    assert_equal %w[ working warmup ],
      css_select("[role=group][aria-label='Bench Press'] option[selected]").map { |option| option["value"] }
  end

  test "removes a workout" do
    delete planned_workout_path(@workout)

    assert_redirected_to program_path(programs(:strength), week: 1)
    assert @workout.reload.deleted?
  end

  test "another user's workout is not found" do
    sign_in_as users(:two)

    get planned_workout_path(@workout)
    assert_response :not_found
    save name: "Mine"
    assert_response :not_found
    post copy_planned_workout_path(@workout), params: { week: 2, day: 1 }
    assert_response :not_found
    delete planned_workout_path(@workout)
    assert_response :not_found
    post program_planned_workouts_path(programs(:strength)), params: { name: "Mine" }, as: :json
    assert_response :not_found
    assert_equal [ @workout ], programs(:strength).planned_workouts.to_a
  end

  private
    def save(version: version_of(@workout.reload), **document)
      patch planned_workout_path(@workout), params: { version:, **document }, as: :json
    end

    def version_of(workout)
      workout.updated_at.iso8601(6)
    end
end
