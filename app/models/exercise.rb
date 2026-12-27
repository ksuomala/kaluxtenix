class Exercise < ApplicationRecord
  include SoftDeletable

  TRACKING_TYPES = %w[ weighted bodyweight hold ].freeze

  belongs_to :user

  enum :tracking_type, TRACKING_TYPES.index_by(&:itself), validate: true

  normalizes :name, with: ->(name) { name.squish }
  normalizes :primary_muscle, with: ->(muscle) { muscle.squish.downcase.presence }
  normalizes :secondary_muscles, with: ->(muscles) { muscles.map { |muscle| muscle.squish.downcase }.uniq }

  validates :name, presence: true
  validates :name, uniqueness: { scope: :user_id, case_sensitive: false, conditions: -> { kept } }, unless: :deleted?
end
