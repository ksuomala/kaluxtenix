class BodyWeightTimeline
  def initialize(user)
    @entries = user.body_weights.order(:measured_on).pluck(:measured_on, :weight_kg)
  end

  # Falls back to the first entry so workouts from before weight tracking still get a load.
  def on(date)
    following = @entries.bsearch_index { |measured_on, _| measured_on > date } || @entries.size
    @entries[[ following - 1, 0 ].max]&.last
  end
end
