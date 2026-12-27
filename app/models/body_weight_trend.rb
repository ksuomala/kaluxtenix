class BodyWeightTrend
  Entry = Data.define(:record, :average_kg)

  WINDOW = 7

  def initialize(user, from:, to:)
    @from, @to = from, to
    @records = user.body_weights.where(measured_on: (from - (2 * WINDOW))..to).order(:measured_on).to_a
  end

  def entries
    @entries ||= @records.select { |record| record.measured_on >= @from }
      .map { |record| Entry.new(record:, average_kg: average_on(record.measured_on)) }
  end

  def average_kg
    entries.last&.average_kg
  end

  def weekly_change_kg
    return if entries.empty?

    previous = average_on(entries.last.record.measured_on - WINDOW)
    average_kg - previous if previous
  end

  private
    def average_on(date)
      weights = @records.select { |record| record.measured_on.between?(date - WINDOW + 1, date) }.map(&:weight_kg)
      weights.sum / weights.size if weights.any?
    end
end
