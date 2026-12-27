class PlannedWorkout < ApplicationRecord
  include SoftDeletable

  belongs_to :program, touch: true
  has_many :planned_sets, -> { kept.order(:position) }
  soft_deletes :planned_sets

  delegate :user, to: :program

  validates :name, presence: true
  validates :week, numericality: { only_integer: true, greater_than: 0 }, allow_nil: true
  validates :day, numericality: { only_integer: true, in: 1..7 }, allow_nil: true

  def start_workout!(id: nil, started_at: Time.current)
    transaction do
      user.workouts.create!(id:, planned_workout: self, name:, started_at:).tap do |workout|
        planned_sets.includes(:exercise).each { |set| workout.workout_sets.create!(set.copyable_attributes) }
      end
    end
  end
end
