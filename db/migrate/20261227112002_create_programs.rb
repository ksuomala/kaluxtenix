class CreatePrograms < ActiveRecord::Migration[8.1]
  def change
    create_table :programs, id: :uuid do |t|
      t.references :user, null: false, foreign_key: true, type: :uuid
      t.string :name, null: false
      t.text :notes
      t.boolean :active, null: false, default: false
      t.date :starts_on
      t.datetime :deleted_at

      t.timestamps
    end
    add_index :programs, :user_id, unique: true, where: "active AND deleted_at IS NULL", name: "index_programs_on_user_id_when_active"

    create_table :planned_workouts, id: :uuid do |t|
      t.references :program, null: false, foreign_key: true, type: :uuid
      t.string :name, null: false
      t.integer :week
      t.integer :day
      t.integer :position, null: false, default: 0
      t.text :notes
      t.datetime :deleted_at

      t.timestamps
    end

    create_table :planned_sets, id: :uuid do |t|
      t.references :planned_workout, null: false, foreign_key: true, type: :uuid
      t.references :exercise, null: false, foreign_key: true, type: :uuid
      t.integer :position, null: false
      t.integer :superset_group
      t.string :set_type, null: false, default: "working"
      t.integer :target_reps_min
      t.integer :target_reps_max
      t.integer :target_seconds
      t.decimal :target_load_kg, precision: 6, scale: 2
      t.decimal :target_rpe, precision: 3, scale: 1
      t.integer :rest_seconds
      t.datetime :deleted_at

      t.timestamps
    end
  end
end
