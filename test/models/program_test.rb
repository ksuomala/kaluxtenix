require "test_helper"

class ProgramTest < ActiveSupport::TestCase
  test "a user has at most one active program" do
    program = users(:one).programs.build(name: "Hypertrophy", active: true)
    assert_not program.valid?

    programs(:strength).soft_delete!
    assert program.valid?
  end

  test "soft deleting a program deletes its workouts and sets and keeps the rows" do
    assert_no_difference -> { PlannedSet.count } do
      programs(:strength).soft_delete!
    end

    assert planned_workouts(:push_day).reload.deleted?
    assert planned_sets(:bench).reload.deleted?
    assert_empty users(:one).programs
  end

  test "soft deleting moves updated_at" do
    program = programs(:strength)

    assert_changes -> { program.reload.updated_at } do
      travel(1.minute) { program.soft_delete! }
    end
  end

  test "the next workout is the first by week, day and position that was never started" do
    program = programs(:strength)
    third = program.planned_workouts.create!(name: "Legs", week: 2, day: 1)
    second = program.planned_workouts.create!(name: "Evening", week: 1, day: 1, position: 1)
    assert_equal planned_workouts(:push_day), program.next_workout

    started = planned_workouts(:push_day).start_workout!
    assert_equal second, program.next_workout

    second.start_workout!
    assert_equal third, program.next_workout

    started.soft_delete!
    assert_equal planned_workouts(:push_day), program.next_workout
  end

  test "there is no next workout when all are started or deleted" do
    programs(:strength).planned_workouts.create!(name: "Legs", week: 2, day: 1).soft_delete!
    planned_workouts(:push_day).start_workout!

    assert_nil programs(:strength).next_workout
  end

  test "the first workout to do is not one skipped in an earlier week" do
    program = programs(:strength)
    program.planned_workouts.create!(name: "Whenever")
    second = program.planned_workouts.create!(name: "Second", week: 2, day: 1)
    third = program.planned_workouts.create!(name: "Third", week: 3, day: 1)
    assert_equal planned_workouts(:push_day), program.reload.first_to_do

    program.update!(starts_on: "2026-12-14")
    travel_to Time.zone.local(2026, 12, 23)
    assert_equal second, program.first_to_do

    second.start_workout!
    assert_equal second, program.reload.first_to_do

    second.workouts.sole.update!(finished_at: Time.current)
    assert_equal third, program.reload.first_to_do

    travel_to Time.zone.local(2027, 1, 20)
    assert_equal planned_workouts(:push_day), program.first_to_do
  end

  test "this week's workouts follow the calendar, or the next workout when there is no start date" do
    program = programs(:strength)
    legs = program.planned_workouts.create!(name: "Legs", week: 1, day: 3)
    later = program.planned_workouts.create!(name: "Later", week: 2, day: 1)
    assert_equal [ planned_workouts(:push_day), legs ], program.workouts_in_week_of(Date.new(2027, 1, 4))

    program.update!(starts_on: Date.new(2026, 12, 30))
    assert_equal [ planned_workouts(:push_day), legs ], program.workouts_in_week_of(Date.new(2027, 1, 3))
    assert_equal [ later ], program.workouts_in_week_of(Date.new(2027, 1, 4))
    assert_empty program.workouts_in_week_of(Date.new(2026, 12, 27))
  end

  test "deactivating the others leaves the program and other users alone" do
    others = users(:two).programs.create!(name: "Theirs", active: true)
    program = users(:one).programs.create!(name: "Hypertrophy")
    program.deactivate_others

    assert_not programs(:strength).reload.active?
    assert others.reload.active?
  end

  test "has as many weeks as chosen, or as its workouts need" do
    program = programs(:strength)
    assert_equal 1, program.week_count

    program.update!(weeks: 4)
    assert_equal 4, program.week_count

    program.planned_workouts.create!(name: "Legs", week: 6, day: 1)
    assert_equal 6, program.reload.week_count
    assert_equal 1, Program.new(name: "Empty").week_count
  end

  test "shows at most 52 weeks, whatever weeks its workouts are in" do
    programs(:strength).planned_workouts.create!(name: "Someday", week: 2_000_000_000, day: 1)

    assert_equal 52, programs(:strength).week_count
  end

  test "has 1 to 52 weeks" do
    [ 0, 53, 1.5, "four" ].each { |weeks| assert_not Program.new(user: users(:one), name: "Long", weeks:).valid? }
    assert Program.new(user: users(:one), name: "Long", weeks: 52).valid?
  end

  test "the current week follows the calendar" do
    program = Program.new(starts_on: "2026-12-16", weeks: 2)

    travel_to(Time.zone.local(2026, 12, 13)) { assert_nil program.current_week }
    travel_to(Time.zone.local(2026, 12, 14)) { assert_equal 1, program.current_week }
    travel_to(Time.zone.local(2026, 12, 27)) { assert_equal 2, program.current_week }
    travel_to(Time.zone.local(2026, 12, 28)) { assert_nil program.current_week }
    assert_nil Program.new(weeks: 2).current_week
  end

  test "an added week repeats the last one" do
    program = programs(:strength)
    program.add_week!
    added = program.reload.planned_workouts.find_by!(week: 2)

    assert_equal 2, program.weeks
    assert_equal [ "Push day", 1 ], added.values_at(:name, :day)
    assert_equal targets(planned_workouts(:push_day)), targets(added)
  end

  test "an added week is empty after an empty one" do
    programs(:strength).update!(weeks: 3)
    programs(:strength).add_week!

    assert_equal 4, programs(:strength).week_count
    assert_equal 1, programs(:strength).planned_workouts.count
  end

  test "fills the empty weeks at the end with the last planned one" do
    program = programs(:strength)
    program.update!(weeks: 4)
    program.planned_workouts.create!(name: "Legs", week: 1, day: 3)
    program.reload.fill_empty_weeks!

    assert_equal [ [ 1, 1 ], [ 1, 3 ], [ 2, 1 ], [ 2, 3 ], [ 3, 1 ], [ 3, 3 ], [ 4, 1 ], [ 4, 3 ] ], program.reload.planned_workouts.pluck(:week, :day)
  end

  test "there is nothing to fill in an empty program" do
    program = users(:one).programs.create!(name: "Empty", weeks: 4)

    assert_no_difference(-> { PlannedWorkout.count }) { program.fill_empty_weeks! }
  end

  test "removing a week moves the later ones and keeps logged workouts" do
    program = programs(:strength)
    logged = planned_workouts(:push_day).start_workout!
    legs = program.planned_workouts.create!(name: "Legs", week: 3, day: 1)
    program.reload.remove_week!(1)

    assert planned_workouts(:push_day).reload.deleted?
    assert_equal planned_workouts(:push_day), logged.reload.planned_workout
    assert_equal 2, legs.reload.week
    assert_equal 2, program.reload.week_count
  end

  test "removing a week the program does not have changes nothing" do
    programs(:strength).update!(weeks: 3)
    programs(:strength).remove_week!(4)

    assert_equal 3, programs(:strength).reload.week_count
  end

  test "the only week stays when its workouts are removed" do
    programs(:strength).remove_week!(1)

    assert_equal 1, programs(:strength).reload.week_count
    assert_empty programs(:strength).planned_workouts
  end

  private
    def targets(planned_workout)
      planned_workout.planned_sets.map(&:copyable_attributes)
    end
end
