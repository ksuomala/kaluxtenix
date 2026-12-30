class User < ApplicationRecord
  has_secure_password
  has_many :sessions, dependent: :destroy
  has_many :api_tokens
  has_many :exercises, -> { kept }
  has_many :programs, -> { kept }
  has_many :planned_workouts, through: :programs
  has_many :workouts, -> { kept }
  has_many :body_weights, -> { kept }

  normalizes :email_address, with: ->(e) { e.strip.downcase }

  validates :email_address, presence: true, uniqueness: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  validates :time_zone, inclusion: { in: ->(_) { TZInfo::Timezone.all_identifiers } }
  validates :password, length: { minimum: 8 }, allow_nil: true

  def adopt_time_zone(name)
    with_lock { update!(time_zone: name) } if time_zone == "UTC" && TZInfo::Timezone.all_identifiers.include?(name)
  end

  def local_date(time = Time.current)
    time.in_time_zone(time_zone).to_date
  end
end
