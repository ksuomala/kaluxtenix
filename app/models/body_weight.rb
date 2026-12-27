class BodyWeight < ApplicationRecord
  include SoftDeletable

  belongs_to :user

  validates :measured_on, presence: true
  validates :measured_on, uniqueness: { scope: :user_id, conditions: -> { kept } }, unless: :deleted?
  validates :weight_kg, numericality: { greater_than: 0, less_than: 1_000 }
end
