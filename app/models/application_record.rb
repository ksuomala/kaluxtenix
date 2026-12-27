class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  self.implicit_order_column = :created_at

  before_create { self.id ||= SecureRandom.uuid_v7 }
end
