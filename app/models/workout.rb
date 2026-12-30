class Workout < ApplicationRecord
  include SoftDeletable

  belongs_to :user
  belongs_to :planned_workout, optional: true
  has_many :workout_sets, -> { kept.order(:position) }
  soft_deletes :workout_sets

  scope :in_progress, -> { where(finished_at: nil).order(started_at: :desc) }

  validates :name, :started_at, presence: true
  validates :finished_at, comparison: { greater_than_or_equal_to: :started_at }, if: -> { started_at && finished_at }
  validate :planned_workout_has_same_owner

  # The list comes from a page that may not know sets added elsewhere, so only this one moves.
  def place_set(set, ids)
    others = workout_sets.reload.to_a - [ set ]
    before = ids.take_while { |id| id != set.id }
    place = others.rindex { |other| other.id.in?(before) }&.next || others.index { |other| other.id.in?(ids) } || others.size

    others.insert(place, set).each_with_index { |other, position| other.update!(position:) if other.position != position }
  end

  def remove_unfinished_sets
    workout_sets.where(completed_at: nil).each(&:soft_delete!)
  end

  private
    def planned_workout_has_same_owner
      errors.add(:planned_workout, "must belong to the same user") if planned_workout && planned_workout.user != user
    end
end
