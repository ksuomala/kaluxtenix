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
end
