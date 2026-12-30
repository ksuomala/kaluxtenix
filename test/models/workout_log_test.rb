require "test_helper"

class WorkoutLogTest < ActiveSupport::TestCase
  test "prefills the load from the target or else last time, and the amount the other way round" do
    past = start(2.days.ago)
    past.workout_sets.first.update!(load_kg: 77.5, reps: 7, completed_at: 2.days.ago)
    past.workout_sets.second.update!(load_kg: 5, seconds: 17, completed_at: 2.days.ago)
    log = WorkoutLog.new(start)

    assert_equal [ [ 80, 7 ], [ 5, 17 ] ], prefilled(log)
  end

  test "prefills from the target the first time" do
    assert_equal [ [ 80, 5 ], [ nil, 20 ] ], prefilled(WorkoutLog.new(start))
  end

  test "a set's own numbers win, and a finished set is not prefilled" do
    workout = start
    workout.workout_sets.first.update!(load_kg: 82.5, reps: 4)
    workout.workout_sets.second.update!(seconds: 12, completed_at: Time.current)
    workout.planned_workout.planned_sets.second.update!(target_load_kg: 5)

    assert_equal [ [ 82.5, 4 ], [ nil, 12 ] ], prefilled(WorkoutLog.new(workout.reload))
  end

  test "the current set is the first unfinished one after the latest finished one, starting over at the end" do
    workout = empty_workout(4)
    first, second, third, fourth = workout.workout_sets.to_a
    assert_equal first, WorkoutLog.new(workout).current_set

    second.update!(reps: 5, load_kg: 80, completed_at: 2.minutes.ago)
    assert_equal third, WorkoutLog.new(workout.reload).current_set

    fourth.update!(reps: 5, load_kg: 80, completed_at: 1.minute.ago)
    assert_equal first, WorkoutLog.new(workout.reload).current_set

    workout.update!(finished_at: Time.current)
    assert_nil WorkoutLog.new(workout).current_set
  end

  test "carries everything the browser needs" do
    past = start(2.days.ago)
    past.workout_sets.first.update!(load_kg: 77.5, reps: 7, completed_at: 2.days.ago)
    workout = start
    json = JSON.parse(WorkoutLog.new(workout).to_json)

    assert_equal workout.workout_sets.ids, json["sets"].pluck("id")
    assert_equal DocumentWriter::FIELDS["WorkoutSet"].sort, (json["sets"].first.keys - [ "id" ]).sort
    assert_equal(
      { "name" => "Bench Press", "tracking_type" => "weighted", "notes" => nil,
        "previous" => { "warmup" => [], "other" => [ { "load_kg" => 77.5, "reps" => 7, "seconds" => nil } ] } },
      json["exercises"][exercises(:bench_press).id]
    )
  end

  private
    def start(started_at = Time.current)
      planned_workouts(:push_day).start_workout!(started_at:)
    end

    def empty_workout(sets)
      users(:one).workouts.create!(name: "Workout", started_at: Time.current).tap do |workout|
        sets.times { |position| workout.workout_sets.create!(exercise: exercises(:bench_press), position:) }
      end
    end

    def prefilled(log)
      log.sets.map { |set| [ log.load_kg(set), log.amount(set) ] }
    end
end
