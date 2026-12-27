class CreateExercises < ActiveRecord::Migration[8.1]
  def change
    create_table :exercises, id: :uuid do |t|
      t.references :user, null: false, foreign_key: true, type: :uuid
      t.string :name, null: false
      t.string :tracking_type, null: false
      t.string :primary_muscle
      t.string :secondary_muscles, array: true, null: false, default: []
      t.string :equipment
      t.text :notes
      t.datetime :deleted_at

      t.timestamps
    end
    add_index :exercises, "user_id, lower(name)", unique: true, where: "deleted_at IS NULL", name: "index_exercises_on_user_id_and_lower_name"
  end
end
