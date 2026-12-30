require "test_helper"

class PreviousSetsTest < ActiveSupport::TestCase
  test "matches by order, warm-ups against warm-ups" do
    warmup, first, second = workout(2.days.ago, [ :bench_press, 40, "warmup" ], [ :bench_press, 80 ], [ :bench_press, 75 ]).workout_sets.to_a
    current = workout(1.hour.ago, [ :bench_press, 80 ], [ :bench_press, 45, "warmup" ], [ :bench_press, 80 ], [ :bench_press, 80 ])

    assert_equal [ first, warmup, second, nil ], previous_for(current)
  end

  test "takes each exercise from its own latest earlier workout" do
    older = workout(9.days.ago, [ :bench_press, 70 ], [ :pull_up, 5 ])
    newer = workout(2.days.ago, [ :bench_press, 80 ])
    workout(1.minute.ago, [ :bench_press, 90 ])
    current = workout(1.hour.ago, [ :pull_up, 10 ], [ :bench_press, 80 ], [ :l_sit, nil ])

    assert_equal [ older.workout_sets.last, newer.workout_sets.first, nil ], previous_for(current)
  end

  test "ignores deleted workouts, deleted sets and sets that were not completed" do
    kept = workout(9.days.ago, [ :bench_press, 70 ])
    workout(3.days.ago, [ :bench_press, 75 ]).soft_delete!
    workout(2.days.ago, [ :bench_press, 77 ]).workout_sets.first.update!(completed_at: nil)
    workout(1.day.ago, [ :bench_press, 79 ]).workout_sets.first.soft_delete!

    assert_equal kept.workout_sets.to_a, previous_for(workout(1.hour.ago, [ :bench_press, 80 ]))
  end

  test "can look up an exercise that is not in the workout yet" do
    pull_up = workout(2.days.ago, [ :pull_up, 10 ]).workout_sets.first
    previous = PreviousSets.new(workout(1.hour.ago), exercise_ids: [ exercises(:pull_up).id ])

    assert_equal [ pull_up ], previous.of(exercises(:pull_up).id)
    assert_empty previous.of(exercises(:pull_up).id, warmup: true)
  end

  test "the number of queries does not grow with the number of sets" do
    workout(2.days.ago, *Array.new(5) { [ :bench_press, 80 ] }, *Array.new(5) { [ :pull_up, 5 ] })
    current = workout(1.hour.ago, *Array.new(5) { [ :bench_press, 80 ] }, *Array.new(5) { [ :pull_up, 5 ] })
    current.workout_sets.load

    assert_queries_count(2) { previous_for(current).each { |set| set.exercise.name } }
  end

  private
    def workout(started_at, *sets)
      users(:one).workouts.create!(name: "Workout", started_at:).tap do |workout|
        sets.each_with_index do |(exercise, load_kg, set_type), position|
          workout.workout_sets.create!(exercise: exercises(exercise), position:, load_kg:, set_type: set_type || "working",
            reps: 5, seconds: 20, completed_at: started_at)
        end
      end
    end

    def previous_for(workout)
      previous = PreviousSets.new(workout)
      workout.workout_sets.map { |set| previous.for(set) }
    end
end
