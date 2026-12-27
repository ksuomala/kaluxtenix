class Program < ApplicationRecord
  include SoftDeletable

  belongs_to :user
  has_many :planned_workouts, -> { kept.order(:week, :day, :position) }
  soft_deletes :planned_workouts

  validates :name, presence: true
  validates :active, inclusion: { in: [ true, false ] }
  validates :active, uniqueness: { scope: :user_id, conditions: -> { kept }, message: "program already exists" },
    if: -> { active? && !deleted? }
end
