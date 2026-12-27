class ApiToken < ApplicationRecord
  SCOPES = %w[ read exercises:write programs:write workouts:write body_weights:write profile:write ].freeze
  PRESETS = {
    "full" => SCOPES,
    "agent" => %w[ read programs:write body_weights:write ]
  }.freeze
  PREFIX = "klx_"

  belongs_to :user

  attr_reader :plaintext

  validates :name, :scopes, presence: true
  validate :scopes_are_known

  before_validation :generate_token, on: :create

  scope :usable, -> { where(revoked_at: nil) }

  class << self
    def authenticate(plaintext)
      usable.find_by(token_digest: digest(plaintext)) if plaintext.present?
    end

    def digest(plaintext)
      OpenSSL::Digest::SHA256.hexdigest(plaintext)
    end
  end

  def allows?(scope)
    scopes.include?(scope)
  end

  def revoke!
    touch(:revoked_at) unless revoked_at?
  end

  def record_use!
    update_columns(last_used_at: Time.current) if last_used_at.nil? || last_used_at.before?(1.minute.ago)
  end

  private
    def generate_token
      @plaintext = PREFIX + SecureRandom.base58(32)
      self.token_digest = self.class.digest(@plaintext)
    end

    def scopes_are_known
      unknown = scopes - SCOPES
      errors.add(:scopes, "include unknown values: #{unknown.join(", ")}") if unknown.any?
    end
end
