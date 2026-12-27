class Workout < ApplicationRecord
  include SoftDeletable

  belongs_to :user
  belongs_to :planned_workout, optional: true
  has_many :workout_sets, -> { kept.order(:position) }
  soft_deletes :workout_sets

  validates :name, :started_at, presence: true
  validates :finished_at, comparison: { greater_than_or_equal_to: :started_at }, if: -> { started_at && finished_at }
  validate :planned_workout_has_same_owner

  private
    def planned_workout_has_same_owner
      errors.add(:planned_workout, "must belong to the same user") if planned_workout && planned_workout.user != user
    end
end
