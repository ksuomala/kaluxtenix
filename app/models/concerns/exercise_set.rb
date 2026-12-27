module ExerciseSet
  extend ActiveSupport::Concern

  SET_TYPES = %w[ warmup working drop failure ].freeze
  MAX_LOAD_KG = 9_999

  included do
    include SoftDeletable

    belongs_to :exercise

    enum :set_type, SET_TYPES.index_by(&:itself), suffix: :set, validate: true

    validates :position, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
    validates :superset_group, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
    validates :target_reps_min, :target_reps_max, :target_seconds,
      numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
    validates :target_reps_max, comparison: { greater_than_or_equal_to: :target_reps_min },
      if: -> { target_reps_min && target_reps_max }
    validates :rest_seconds, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
    validates :target_rpe, inclusion: { in: 1..10 }, allow_nil: true
    validates_load :target_load_kg
    validate :exercise_has_same_owner
  end

  class_methods do
    def validates_load(attribute)
      validates attribute, numericality: { in: -MAX_LOAD_KG..MAX_LOAD_KG }, allow_nil: true
      validates attribute, numericality: { greater_than_or_equal_to: 0, message: "can only be negative for bodyweight and hold exercises" },
        allow_nil: true, if: -> { exercise&.weighted? }
    end
  end

  private
    def exercise_has_same_owner
      errors.add(:exercise, "must belong to the same user") if exercise && owner && exercise.user_id != owner.id
    end
end
