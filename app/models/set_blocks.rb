class SetBlocks
  include Enumerable

  Block = Data.define(:exercises, :rounds) do
    def sets
      rounds.flatten
    end

    def superset?
      exercises.many?
    end

    def label(set)
      set.warmup_set? ? "W" : number(set).to_s
    end

    def number(set)
      sets.select { |other| other.exercise_id == set.exercise_id && other.warmup_set? == set.warmup_set? }.index(set).next
    end
  end

  def initialize(sets)
    @sets = sets
  end

  def each(&)
    @sets.chunk_while { |set, following| group_of(set) == group_of(following) }
      .map { |sets| Block.new(exercises: sets.map(&:exercise).uniq, rounds: rounds_of(sets)) }.each(&)
  end

  private
    def group_of(set)
      set.superset_group ? [ :superset, set.superset_group ] : [ :exercise, set.exercise_id ]
    end

    def rounds_of(sets)
      by_exercise = sets.group_by(&:exercise_id).values
      return sets.zip if by_exercise.one?

      # Otherwise an exercise with warm-ups would be a round behind its partner.
      warmups, others = by_exercise.map { |own| own.partition(&:warmup_set?) }.transpose
      alternate(warmups) + alternate(others)
    end

    def alternate(by_exercise)
      Array.new(by_exercise.map(&:size).max) { |round| by_exercise.filter_map { |own| own[round] } }
    end
end
