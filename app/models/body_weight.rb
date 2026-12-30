class BodyWeight < ApplicationRecord
  include SoftDeletable

  TYPED_KG = 30..300

  belongs_to :user

  validates :measured_on, presence: true
  validates :measured_on, uniqueness: { scope: :user_id, conditions: -> { kept } }, unless: :deleted?
  validates :weight_kg, numericality: { greater_than: 0, less_than: 1_000 }

  class << self
    # NULLs sort first in a descending Postgres order, so a live entry wins over deleted ones.
    def on(user, date)
      where(user:, measured_on: date).order(deleted_at: :desc)
    end

    def entry_for(user, date)
      on(user, date).first_or_initialize.tap { |entry| entry.deleted_at = nil }
    end

    # Narrower than the validation: a typed 804 is a missing decimal point, not a weight.
    def typed_kg(text)
      kg = text.to_s.strip.tr(",", ".")[/\A\d+(\.\d*)?\z/]&.to_d
      kg if kg && TYPED_KG.cover?(kg)
    end
  end
end
