module LogHelper
  SET_TYPE_NAMES = { "warmup" => "Warm-up", "working" => "Working", "drop" => "Drop", "failure" => "Failure" }.freeze

  def set_title(block, set)
    "#{set.exercise.name}, #{set.warmup_set? ? "warm-up" : "set"} #{block.number(set)}"
  end

  def set_caption(block, set)
    type = SET_TYPE_NAMES[set.set_type] unless set.working_set?
    block.superset? ? [ set.exercise.name, type&.downcase ].compact.join(", ") : type
  end

  def block_title(block)
    block.exercises.map(&:name).join(" + ")
  end

  def block_target(block)
    rounds = block.rounds.map { |round| [ round, round_target(round) ] }
    rounds = rounds.reject { |round, _| round.all?(&:warmup_set?) }.presence || rounds
    round, target = rounds.find { |sets, _| sets.any? { |set| set.completed_at.nil? } } || rounds.last
    return if target.empty?

    place = "#{block.superset? ? "round" : "set"} #{block.number(round.first)}" if rounds.uniq(&:last).many?
    label = [ ("superset" if block.superset?), place ].compact.join(", ").upcase_first
    [ label.presence, target ].compact.join(": ")
  end

  def previous_parts(last, exercise)
    return [ "First time" ] unless last

    load = load_text(last.load_kg, exercise) unless exercise.hold? && !last.load_kg&.nonzero?
    amount = exercise.hold? ? seconds_text(last.seconds) : last.reps
    [ load, amount ].compact.each_with_index.map { |part, index| index.zero? ? part.to_s : "× #{part}" }
  end

  def difference_tag(now, before, unit)
    difference = (now || 0) - (before || 0)
    unit = "reps" if unit == "rep" && difference.abs != 1
    text = "#{"+" if difference.positive?}#{plain_number(difference)} #{unit}" unless difference.zero?
    tag.span(text, class: "log-difference", data: { part: "difference", down: ("" if difference.negative?) })
  end

  def planned_day(planned_workout)
    date = planned_workout.scheduled_on
    date&.today? ? "Today" : (l(date, format: :short_day) if date)
  end

  def planned_block_text(block)
    rounds = block.rounds.reject { |round| round.all?(&:warmup_set?) }.presence || block.rounds
    targets = rounds.map { |round| round_target(round) }.uniq
    return pluralize(rounds.size, block.superset? ? "round" : "set") if targets.many? || targets.first.empty?

    "#{rounds.size} × #{targets.first}"
  end

  private
    def round_target(round)
      round.map { |set| target_text(set) }.compact_blank.join(", then ")
    end
end
