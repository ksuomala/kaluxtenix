require "test_helper"

class LogHelperTest < ActionView::TestCase
  include FormatHelper

  test "names sets by exercise, kind and number" do
    block = block_of(set(set_type: "warmup"), set(set_type: "warmup"), set, set(set_type: "drop"))

    assert_equal [ "Bench Press, warm-up 1", "Bench Press, warm-up 2", "Bench Press, set 1", "Bench Press, set 2" ],
      block.sets.map { |set| set_title(block, set) }
    assert_equal [ "Warm-up", "Warm-up", nil, "Drop" ], block.sets.map { |set| set_caption(block, set) }

    superset = block_of(set(superset_group: 1), set(exercise: exercises(:l_sit), superset_group: 1, set_type: "failure"))
    assert_equal [ "Bench Press", "L-sit, failure" ], superset.sets.map { |set| set_caption(superset, set) }
  end

  test "the target of a block leaves warm-ups out" do
    target = { target_reps_min: 6, target_reps_max: 8, target_load_kg: 80 }

    assert_equal "6–8 reps at 80 kg", block_target(block_of(set(set_type: "warmup", target_reps_min: 10), set(**target), set(**target)))
    assert_nil block_target(block_of(set))
  end

  test "different targets show the one that is up next" do
    first, second = set(target_reps_min: 5, completed_at: Time.current), set(target_reps_min: 3)
    assert_equal "Set 2: 3 reps", block_target(block_of(first, second))

    second.completed_at = Time.current
    first.completed_at = nil
    assert_equal "Set 1: 5 reps", block_target(block_of(first, second))
  end

  test "the target of a superset" do
    sets = [ set(superset_group: 1, target_reps_min: 8), set(superset_group: 1, exercise: exercises(:l_sit), target_seconds: 20) ]
    assert_equal "Superset: 8 reps, then 20 s", block_target(block_of(*sets))

    sets << set(superset_group: 1, target_reps_min: 6, completed_at: Time.current)
    assert_equal "Superset, round 1: 8 reps, then 20 s", block_target(block_of(*sets))
  end

  test "planned blocks in short" do
    assert_equal "2 × 5 reps at 80 kg", planned_block_text(block_of(set(set_type: "warmup"), *Array.new(2) { set(target_reps_min: 5, target_load_kg: 80) }))
    assert_equal "2 sets", planned_block_text(block_of(set(target_reps_min: 5), set(target_reps_min: 3)))
    assert_equal "1 round", planned_block_text(block_of(set(superset_group: 1), set(superset_group: 1, exercise: exercises(:l_sit))))
  end

  test "differences" do
    assert_dom_equal %(<span class="log-difference" data-part="difference">+2.5 kg</span>), difference_tag(82.5, 80, "kg")
    assert_dom_equal %(<span class="log-difference" data-part="difference" data-down="">−1 rep</span>), difference_tag(6, 7, "rep")
    assert_dom_equal %(<span class="log-difference" data-part="difference">+2 reps</span>), difference_tag(9, 7, "rep")
    assert_dom_equal %(<span class="log-difference" data-part="difference"></span>), difference_tag(nil, 0, "kg")
  end

  private
    def set(exercise: exercises(:bench_press), **attributes)
      WorkoutSet.new(exercise:, **attributes)
    end

    def block_of(*sets)
      SetBlocks.new(sets).first
    end
end
