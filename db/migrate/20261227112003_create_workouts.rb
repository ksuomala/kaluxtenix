class CreateWorkouts < ActiveRecord::Migration[8.1]
  def change
    create_table :workouts, id: :uuid do |t|
      t.references :user, null: false, foreign_key: true, type: :uuid, index: false
      t.references :planned_workout, foreign_key: true, type: :uuid
      t.string :name, null: false
      t.datetime :started_at, null: false
      t.datetime :finished_at
      t.text :notes
      t.datetime :deleted_at

      t.timestamps
      t.index %i[ user_id started_at ]
    end

    create_table :workout_sets, id: :uuid do |t|
      t.references :workout, null: false, foreign_key: true, type: :uuid
      t.references :exercise, null: false, foreign_key: true, type: :uuid
      t.integer :position, null: false
      t.integer :superset_group
      t.string :set_type, null: false, default: "working"
      t.integer :reps
      t.integer :seconds
      t.decimal :load_kg, precision: 6, scale: 2
      t.decimal :rpe, precision: 3, scale: 1
      t.datetime :completed_at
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
