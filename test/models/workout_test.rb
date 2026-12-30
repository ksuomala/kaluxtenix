require "test_helper"

class WorkoutTest < ActiveSupport::TestCase
  test "cannot finish before it starts" do
    assert_not users(:one).workouts.build(name: "Legs", started_at: Time.current, finished_at: 1.hour.ago).valid?
  end

  test "rejects another user's planned workout" do
    workout = users(:two).workouts.build(name: "Push", started_at: Time.current, planned_workout: planned_workouts(:push_day))

    assert_not workout.valid?
  end

  test "the workout in progress is the latest unfinished one" do
    users(:one).workouts.create!(name: "Forgotten", started_at: 2.days.ago)
    current = users(:one).workouts.create!(name: "Now", started_at: 1.hour.ago)
    users(:one).workouts.create!(name: "Done", started_at: 30.minutes.ago, finished_at: 1.minute.ago)

    assert_equal current, users(:one).workouts.in_progress.first
  end

  test "places a set after the last one that comes before it in the list, and moves nothing else" do
    workout = workout_with_sets(4)
    first, unlisted, third, added = workout.workout_sets.to_a
    workout.place_set(added, [ first.id, SecureRandom.uuid, added.id, third.id ])

    assert_equal [ first, added, unlisted, third ], workout.workout_sets.reload
    assert_equal [ 0, 1, 2, 3 ], workout.workout_sets.map(&:position)
  end

  test "places a set before the first one after it, or last, when none before it is there" do
    workout = workout_with_sets(3)
    first, second, added = workout.workout_sets.to_a

    workout.place_set(added, [ SecureRandom.uuid, added.id, second.id ])
    assert_equal [ first, added, second ], workout.workout_sets.reload
    workout.place_set(added, [ added.id ])
    assert_equal [ first, second, added ], workout.workout_sets.reload
  end

  test "removes only unfinished sets" do
    workout = workout_with_sets(3)
    finished = workout.workout_sets.second
    finished.update!(reps: 5, load_kg: 80, completed_at: Time.current)
    workout.remove_unfinished_sets

    assert_equal [ finished ], workout.workout_sets.reload
  end

  private
    def workout_with_sets(count)
      users(:one).workouts.create!(name: "Workout", started_at: Time.current).tap do |workout|
        count.times { |position| workout.workout_sets.create!(exercise: exercises(:bench_press), position:) }
      end
    end
end
