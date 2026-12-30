class BodyWeightTrend
  Entry = Data.define(:record, :average_kg, :days_averaged) do
    delegate :weight_kg, to: :record

    def date
      record.measured_on
    end
  end

  WINDOW = 7
  TICK_STEPS = [ 1, 2, 5, 10, 20, 50, 100, 200, 500 ].freeze

  attr_reader :from, :to

  def initialize(user, from:, to:)
    @from, @to = from, to
    @records = user.body_weights.where(measured_on: (from - (2 * WINDOW))..to).order(:measured_on).to_a
  end

  def entries
    @entries ||= @records.select { |record| record.measured_on >= from }.map do |record|
      weights = weights_until(record.measured_on)
      Entry.new(record:, average_kg: mean(weights), days_averaged: weights.size)
    end
  end

  def average_kg
    entries.last&.average_kg
  end

  def weekly_change_kg
    return if entries.empty?

    previous = mean(weights_until(entries.last.date - WINDOW))
    average_kg - previous if previous
  end

  # An average of older entries says nothing about the last 7 days.
  def current?
    entries.any? && entries.last.date > to - WINDOW
  end

  def days
    return {} if entries.empty?

    by_date = entries.index_by(&:date)
    (entries.first.date..entries.last.date).index_with { |date| by_date[date] }
  end

  # Averages with no day in common are not joined, so that a line never crosses a long gap.
  def runs
    entries.slice_when { |entry, following| following.date - entry.date >= WINDOW }.to_a
  end

  # At least 1 kg apart, so that ordinary daily variation does not look like a trend.
  def ticks
    low, high = entries.flat_map { |entry| [ entry.weight_kg, entry.average_kg ] }.minmax
    return [] unless low

    TICK_STEPS.lazy.map { |step| ticks_around((low + high) / 2, step) }.find { |ticks| ticks.first <= low && ticks.last >= high }
  end

  private
    def weights_until(date)
      @records.select { |record| record.measured_on.between?(date - WINDOW + 1, date) }.map(&:weight_kg)
    end

    def mean(weights)
      weights.sum / weights.size if weights.any?
    end

    def ticks_around(middle, step)
      lowest = [ ((middle / step) - 1.5).round, 0 ].max
      Array.new(4) { |index| (lowest + index) * step }
    end
end
