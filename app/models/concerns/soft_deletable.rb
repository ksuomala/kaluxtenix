module SoftDeletable
  extend ActiveSupport::Concern

  included do
    class_attribute :soft_deleted_children, default: []

    scope :kept, -> { where(deleted_at: nil) }
  end

  class_methods do
    def soft_deletes(*associations)
      self.soft_deleted_children = associations
    end
  end

  def deleted?
    deleted_at?
  end

  def soft_delete!
    return if deleted?

    transaction do
      soft_deleted_children.each { |name| public_send(name).each(&:soft_delete!) }
      touch(:deleted_at)
    end
  end
end
