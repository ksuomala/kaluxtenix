class WorkoutSet < ApplicationRecord
  include ExerciseSet

  # Epley overestimates badly at higher reps.
  MAX_REPS_FOR_ESTIMATE = 12

  belongs_to :workout, touch: true

  scope :completed, -> { kept.where.not(completed_at: nil).joins(:workout).merge(Workout.kept) }

  validates :reps, :seconds, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
  validates :rpe, numericality: { in: 1..10 }, allow_nil: true
  validates_load :load_kg

  validate :completed_set_has_results, if: -> { completed_at? && exercise }

  def counts_towards_stats?
    !warmup_set? && (exercise.hold? ? seconds : reps).to_i.positive?
  end

  def effective_load_kg(body_weight_kg)
    return load_kg if exercise.weighted?

    body_weight_kg + (load_kg || 0) if body_weight_kg
  end

  def estimated_one_rep_max_kg(body_weight_kg)
    load = effective_load_kg(body_weight_kg)
    return if load.nil? || exercise.hold? || !reps.to_i.between?(1, MAX_REPS_FOR_ESTIMATE)

    reps == 1 ? load : load * (1 + reps / 30r)
  end

  def volume_kg(body_weight_kg)
    load = effective_load_kg(body_weight_kg)
    load * reps if load && reps && !exercise.hold?
  end

  private
    def completed_set_has_results
      required_results.each { |attribute| errors.add(attribute, :blank) if public_send(attribute).nil? }
    end

    def required_results
      case exercise.tracking_type
      when "weighted" then %i[ reps load_kg ]
      when "bodyweight" then %i[ reps ]
      when "hold" then %i[ seconds ]
      else []
      end
    end

    def owner
      workout&.user
    end
end
