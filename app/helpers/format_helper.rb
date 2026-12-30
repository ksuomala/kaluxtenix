module FormatHelper
  def plain_number(value)
    number_with_precision(value, precision: 2, strip_insignificant_zeros: true)&.sub("-", "−")
  end

  def load_value(value, exercise)
    return plain_number(value) if exercise.weighted?
    return "BW" if value.nil? || value.zero?

    "#{"+" if value.positive?}#{plain_number(value)}"
  end

  def load_text(value, exercise)
    text = load_value(value, exercise)
    text.nil? || text == "BW" ? text : "#{text} kg"
  end

  def reps_text(min, max = min)
    range = [ min, max ].compact.uniq
    "#{range.join("–")} #{range == [ 1 ] ? "rep" : "reps"}" if range.any?
  end

  def seconds_text(seconds)
    "#{seconds} s" if seconds
  end

  def clock(seconds)
    return if seconds.nil?

    hours, minutes = (seconds / 60).divmod(60)
    hours.positive? ? format("%d:%02d:%02d", hours, minutes, seconds % 60) : format("%d:%02d", minutes, seconds % 60)
  end

  def target_text(set)
    amount = set.exercise.hold? ? seconds_text(set.target_seconds) : reps_text(set.target_reps_min, set.target_reps_max)
    load = load_text(set.target_load_kg, set.exercise) if set.target_load_kg&.nonzero?
    rpe = "RPE #{plain_number(set.target_rpe)}" if set.target_rpe

    [ [ amount, load ].compact.join(" at ").presence, rpe ].compact.join(", ")
  end
end
