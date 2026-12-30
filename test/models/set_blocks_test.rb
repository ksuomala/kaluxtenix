require "test_helper"

class SetBlocksTest < ActiveSupport::TestCase
  test "neighbouring sets of one exercise form a block" do
    sets = [ set(:bench_press), set(:bench_press), set(:pull_up), set(:bench_press) ]
    blocks = SetBlocks.new(sets).to_a

    assert_equal [ sets[0..1], [ sets[2] ], [ sets[3] ] ], blocks.map(&:sets)
    assert_equal [ [ sets[0] ], [ sets[1] ] ], blocks.first.rounds
    assert_not blocks.first.superset?
  end

  test "a superset is in rounds when stored one exercise after the other" do
    bench, l_sit = Array.new(3) { set(:bench_press, group: 1) }, Array.new(2) { set(:l_sit, group: 1) }
    block = SetBlocks.new(bench + l_sit).sole

    assert block.superset?
    assert_equal [ exercises(:bench_press), exercises(:l_sit) ], block.exercises
    assert_equal [ [ bench[0], l_sit[0] ], [ bench[1], l_sit[1] ], [ bench[2] ] ], block.rounds
  end

  test "a superset is in the same rounds when stored interleaved" do
    sets = [ set(:l_sit, group: 1), set(:bench_press, group: 1), set(:l_sit, group: 1), set(:bench_press, group: 1) ]
    block = SetBlocks.new(sets).sole

    assert_equal [ exercises(:l_sit), exercises(:bench_press) ], block.exercises
    assert_equal sets, block.sets
  end

  test "warm-ups in a superset get rounds of their own before the others" do
    warmup, *bench = set(:bench_press, group: 1, set_type: "warmup"), set(:bench_press, group: 1), set(:bench_press, group: 1)
    pull_ups = [ set(:pull_up, group: 1), set(:pull_up, group: 1), set(:pull_up, group: 1, set_type: "failure") ]
    block = SetBlocks.new([ pull_ups[0], warmup, bench[0], *pull_ups[1..], bench[1] ]).sole

    assert block.superset?
    assert_equal [ exercises(:pull_up), exercises(:bench_press) ], block.exercises
    assert_equal [ [ warmup ], [ pull_ups[0], bench[0] ], [ pull_ups[1], bench[1] ], [ pull_ups[2] ] ], block.rounds
    assert_equal %w[ W 1 2 3 ], block.rounds.map { |round| block.label(round.first) }
  end

  test "a warm-up between the other sets of a single exercise stays there" do
    sets = [ set(:bench_press), set(:bench_press, set_type: "warmup"), set(:bench_press) ]

    assert_equal sets, SetBlocks.new(sets).sole.sets
  end

  test "neighbouring supersets, and the same exercise outside a superset, stay apart" do
    sets = [ set(:pull_up), set(:pull_up, group: 1), set(:l_sit, group: 1), set(:pull_up, group: 2), set(:l_sit, group: 2) ]

    assert_equal [ 1, 2, 2 ], SetBlocks.new(sets).map { |block| block.sets.size }
  end

  test "labels number the sets of each exercise and leave warm-ups out" do
    sets = [ set(:bench_press, set_type: "warmup"), set(:bench_press), set(:bench_press, set_type: "drop") ]
    block = SetBlocks.new(sets).sole
    superset = SetBlocks.new([ set(:pull_up, group: 1), set(:l_sit, group: 1), set(:pull_up, group: 1) ]).sole

    assert_equal %w[ W 1 2 ], block.sets.map { |set| block.label(set) }
    assert_equal [ 1, 1, 2 ], block.sets.map { |set| block.number(set) }
    assert_equal %w[ 1 1 2 ], superset.sets.map { |set| superset.label(set) }
  end

  test "works on an association and on no sets" do
    assert_equal [ [ exercises(:bench_press) ], [ exercises(:l_sit) ] ],
      SetBlocks.new(planned_workouts(:push_day).planned_sets).map(&:exercises)
    assert_empty SetBlocks.new([]).to_a
  end

  private
    def set(exercise, group: nil, set_type: "working")
      PlannedSet.new(exercise: exercises(exercise), superset_group: group, set_type:)
    end
end
