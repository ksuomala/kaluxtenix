require "test_helper"

class WorkoutSetsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in_as users(:one)
    @workout = planned_workouts(:push_day).start_workout!
    @bench, @l_sit = @workout.workout_sets.to_a
  end

  test "saves a set, and repeating it changes nothing" do
    completed_at = Time.current.iso8601(3)

    2.times do
      put_set(@bench.id, load_kg: 82.5, reps: 7, rpe: 8.5, completed_at:)
      assert_response :no_content
    end

    assert_equal [ 82.5, 7, 8.5, completed_at ], [ *@bench.reload.values_at(:load_kg, :reps, :rpe), @bench.completed_at.iso8601(3) ]
    assert_equal [ 5, 8, 180 ], @bench.values_at(:target_reps_min, :target_reps_max, :rest_seconds)
    assert_equal 2, @workout.workout_sets.reload.size
  end

  test "creates a set with the browser's id at its place" do
    id = SecureRandom.uuid

    assert_difference -> { WorkoutSet.count }, 1 do
      2.times { put_set id, order: [ @bench.id, id, @l_sit.id ], exercise_id: exercises(:pull_up).id }
    end
    assert_equal [ @bench.id, id, @l_sit.id ], @workout.workout_sets.reload.ids
  end

  test "brings back a removed set at its place" do
    @bench.soft_delete!
    @workout.workout_sets.reload.sole.update!(position: 0)
    put_set @bench.id, load_kg: 80

    assert_not @bench.reload.deleted?
    assert_equal [ @bench, @l_sit ], @workout.workout_sets.reload
  end

  test "writes only what was changed in the browser, unless the set is new" do
    @bench.update!(reps: 12, target_load_kg: 85)
    put_set @bench.id, changed: %w[ rpe ], rpe: 8, reps: nil, target_load_kg: 80
    assert_response :no_content
    assert_equal [ 8, 12, 85 ], @bench.reload.values_at(:rpe, :reps, :target_load_kg)

    id = SecureRandom.uuid
    put_set id, changed: %w[ rpe ], rpe: 8, target_load_kg: 80
    assert_equal [ 8, 80 ], WorkoutSet.find(id).values_at(:rpe, :target_load_kg)
  end

  test "does not move a set the browser has in another order" do
    put_set @bench.id, order: [ @l_sit.id, @bench.id ], reps: 5

    assert_equal [ @bench, @l_sit ], @workout.workout_sets.reload
  end

  test "turns away a save that does not know the latest version, and tells it" do
    late = version
    put_set @bench.id, reps: 9
    assert_equal version, response.headers["X-Version"]
    assert_not_equal late, version

    [ late, nil ].each do |outdated|
      put_set @bench.id, version: outdated, reps: 6
      assert_response :conflict
      assert_equal version, response.headers["X-Version"]
      delete workout_set_path(@workout, @bench.id), headers: { "X-Version" => outdated }, as: :json
      assert_response :conflict
    end
    assert_equal 9, @bench.reload.reps
    assert_not @bench.deleted?
  end

  test "a save that changes nothing also makes earlier ones outdated" do
    assert_changes(-> { version }) { put_set @bench.id }
    assert_changes(-> { version }) { delete_set SecureRandom.uuid }
  end

  test "says what is wrong and saves nothing" do
    put_set @bench.id, load_kg: -5, reps: "many", rpe: 11, completed_at: Time.current.iso8601

    assert_response :unprocessable_content
    assert_equal(
      { "rpe" => "must be from 1 to 10", "reps" => "is not a number", "load_kg" => "can only be negative for bodyweight and hold exercises" },
      response.parsed_body.dig("error", "details").to_h(&:values)
    )
    assert_nil @bench.reload.completed_at
  end

  test "rejects a finished set without numbers and a number that does not fit" do
    put_set @bench.id, completed_at: Time.current.iso8601
    assert_equal %w[ reps load_kg ], response.parsed_body.dig("error", "details").pluck("path")

    put_set @bench.id, reps: 10**12
    assert_response :unprocessable_content
    assert_equal [ "A number is too large" ], response.parsed_body.dig("error", "details").pluck("message")
  end

  test "removes a set, also when it is not there" do
    [ @bench.id, SecureRandom.uuid ].each do |id|
      delete_set id
      assert_response :no_content
    end

    assert @bench.reload.deleted?
    assert_equal [ @l_sit ], @workout.workout_sets.reload
  end

  test "moves the workout in the sync feed" do
    assert_changes -> { @workout.reload.updated_at } do
      travel(1.minute) { put_set @bench.id, load_kg: 80 }
    end
  end

  test "another user's workout and exercise cannot be used" do
    put_set @bench.id, exercise_id: exercises(:other_users_squat).id
    assert_response :unprocessable_content

    sign_in_as users(:two)
    put_set @bench.id, load_kg: 80
    assert_response :not_found
    delete_set @bench.id
    assert_response :not_found
    assert_not @bench.reload.deleted?
  end

  test "an expired sign-in is told as such" do
    sign_out
    put_set @bench.id, load_kg: 80

    assert_response :unauthorized
  end

  test "a page of someone else who was signed in before cannot save" do
    put_set @bench.id, headers: { "X-User" => users(:two).id }, reps: 5
    assert_response :unauthorized

    put_set @bench.id, headers: { "X-User" => users(:one).id }, reps: 5
    assert_response :no_content
  end

  private
    def put_set(id, order: [ @bench.id, @l_sit.id ], changed: nil, version: self.version, headers: {}, **attributes)
      put workout_set_path(@workout, id), headers: { "X-Version" => version, **headers }, as: :json,
        params: { set: { exercise_id: exercises(:bench_press).id, **attributes }, order:, changed: }.compact
    end

    def delete_set(id)
      delete workout_set_path(@workout, id), headers: { "X-Version" => version }, as: :json
    end

    def version
      @workout.reload.cache_version
    end
end
