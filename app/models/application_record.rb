class ApplicationRecord < ActiveRecord::Base
  primary_abstract_class

  UUID_FORMAT = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/

  self.implicit_order_column = :created_at

  before_create { self.id ||= SecureRandom.uuid_v7 }
end
