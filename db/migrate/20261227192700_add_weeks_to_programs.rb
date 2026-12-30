class AddWeeksToPrograms < ActiveRecord::Migration[8.1]
  def change
    add_column :programs, :weeks, :integer
  end
end
