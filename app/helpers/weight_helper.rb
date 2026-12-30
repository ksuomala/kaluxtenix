module WeightHelper
  # Always with a decimal, as on a scale, so that a column of weights lines up.
  def weight_text(value)
    text = plain_number(value)
    text.nil? || text.include?(".") ? text : "#{text}.0"
  end

  def weight_average(value)
    number_with_precision(value, precision: 2)
  end

  def weight_average_title(trend)
    counted = trend.entries.last.days_averaged
    trend.current? && counted < BodyWeightTrend::WINDOW ? "Average, #{counted} of 7 days" : "7-day average"
  end

  def weight_change(value)
    rounded = value.round(2)
    "#{"+" if rounded.positive?}#{weight_average(rounded)}".sub("-", "−")
  end

  def weight_day(date)
    l(date, format: date.year == Date.current.year ? :day : "%A %-d %B %Y")
  end

  def weight_row_day(date)
    date.today? ? "Today" : l(date, format: :short_day)
  end

  def weight_prompt(chosen:, entry:, latest:)
    if entry || latest.nil?
      "Enter a weight in kg"
    elsif chosen
      "No weight saved for this day"
    else
      "Last weighed #{weight_row_day(latest.measured_on)}"
    end
  end

  # A square line cap keeps its shape when the chart stretches; a rect would not.
  def weight_squares(trend, entries)
    entries.map { |entry| "M#{weight_point(trend, entry.date, entry.weight_kg)}h.001" }.join
  end

  def weight_line(trend)
    trend.runs.map { |run| "M#{run.map { |entry| weight_point(trend, entry.date, entry.average_kg) }.join("L")}" }.join
  end

  def weight_chart_label(trend)
    first, last = trend.entries.first, trend.entries.last
    label = "Body weight from #{l(trend.from, format: "%-d %B")} to #{l(trend.to, format: "%-d %B")}."
    return "#{label} One weight, #{weight_text(first.weight_kg)} kg on #{weight_day(first.date)}." if first == last

    "#{label} #{trend.entries.size} daily weights, with a 7-day average that goes from " \
      "#{weight_average(first.average_kg)} kg to #{weight_average(last.average_kg)} kg."
  end

  private
    def weight_point(trend, date, kg)
      "#{(date - trend.from).to_i + 0.5} #{(trend.ticks.last - kg).round(3).to_f}"
    end
end
