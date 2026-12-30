class PlannedSet < ApplicationRecord
  include ExerciseSet

  COPIED_TO_WORKOUT = %w[
    position superset_group set_type target_reps_min target_reps_max
    target_seconds target_load_kg target_rpe rest_seconds
  ].freeze

  belongs_to :planned_workout, touch: true

  def copyable_attributes
    attributes.slice(*COPIED_TO_WORKOUT).merge(exercise:)
  end

  def repeats?(other)
    copyable_attributes.except("position") == other.copyable_attributes.except("position")
  end

  private
    def owner
      planned_workout&.user
    end
end
