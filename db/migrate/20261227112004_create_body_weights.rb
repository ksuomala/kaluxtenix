class CreateBodyWeights < ActiveRecord::Migration[8.1]
  def change
    create_table :body_weights, id: :uuid do |t|
      t.references :user, null: false, foreign_key: true, type: :uuid
      t.date :measured_on, null: false
      t.decimal :weight_kg, precision: 5, scale: 2, null: false
      t.datetime :deleted_at

      t.timestamps
      t.index %i[ user_id measured_on ], unique: true, where: "deleted_at IS NULL"
    end
  end
end
