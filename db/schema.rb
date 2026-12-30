# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_27_192700) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "api_tokens", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "name", null: false
    t.string "token_digest", null: false
    t.string "scopes", default: [], null: false, array: true
    t.datetime "last_used_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["token_digest"], name: "index_api_tokens_on_token_digest", unique: true
    t.index ["user_id"], name: "index_api_tokens_on_user_id"
  end

  create_table "body_weights", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.date "measured_on", null: false
    t.decimal "weight_kg", precision: 5, scale: 2, null: false
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "measured_on"], name: "index_body_weights_on_user_id_and_measured_on", unique: true, where: "(deleted_at IS NULL)"
    t.index ["user_id"], name: "index_body_weights_on_user_id"
  end

  create_table "exercises", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "name", null: false
    t.string "tracking_type", null: false
    t.string "primary_muscle"
    t.string "secondary_muscles", default: [], null: false, array: true
    t.string "equipment"
    t.text "notes"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "user_id, lower((name)::text)", name: "index_exercises_on_user_id_and_lower_name", unique: true, where: "(deleted_at IS NULL)"
    t.index ["user_id"], name: "index_exercises_on_user_id"
  end

  create_table "planned_sets", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "planned_workout_id", null: false
    t.uuid "exercise_id", null: false
    t.integer "position", null: false
    t.integer "superset_group"
    t.string "set_type", default: "working", null: false
    t.integer "target_reps_min"
    t.integer "target_reps_max"
    t.integer "target_seconds"
    t.decimal "target_load_kg", precision: 6, scale: 2
    t.decimal "target_rpe", precision: 3, scale: 1
    t.integer "rest_seconds"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["exercise_id"], name: "index_planned_sets_on_exercise_id"
    t.index ["planned_workout_id"], name: "index_planned_sets_on_planned_workout_id"
  end

  create_table "planned_workouts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "program_id", null: false
    t.string "name", null: false
    t.integer "week"
    t.integer "day"
    t.integer "position", default: 0, null: false
    t.text "notes"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["program_id"], name: "index_planned_workouts_on_program_id"
  end

  create_table "programs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "name", null: false
    t.text "notes"
    t.boolean "active", default: false, null: false
    t.date "starts_on"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "weeks"
    t.index ["user_id"], name: "index_programs_on_user_id"
    t.index ["user_id"], name: "index_programs_on_user_id_when_active", unique: true, where: "(active AND (deleted_at IS NULL))"
  end

  create_table "sessions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "users", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "email_address", null: false
    t.string "password_digest", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "time_zone", default: "UTC", null: false
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
  end

  create_table "workout_sets", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "workout_id", null: false
    t.uuid "exercise_id", null: false
    t.integer "position", null: false
    t.integer "superset_group"
    t.string "set_type", default: "working", null: false
    t.integer "reps"
    t.integer "seconds"
    t.decimal "load_kg", precision: 6, scale: 2
    t.decimal "rpe", precision: 3, scale: 1
    t.datetime "completed_at"
    t.integer "target_reps_min"
    t.integer "target_reps_max"
    t.integer "target_seconds"
    t.decimal "target_load_kg", precision: 6, scale: 2
    t.decimal "target_rpe", precision: 3, scale: 1
    t.integer "rest_seconds"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["exercise_id"], name: "index_workout_sets_on_exercise_id"
    t.index ["workout_id"], name: "index_workout_sets_on_workout_id"
  end

  create_table "workouts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.uuid "planned_workout_id"
    t.string "name", null: false
    t.datetime "started_at", null: false
    t.datetime "finished_at"
    t.text "notes"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["planned_workout_id"], name: "index_workouts_on_planned_workout_id"
    t.index ["user_id", "started_at"], name: "index_workouts_on_user_id_and_started_at"
  end

  add_foreign_key "api_tokens", "users"
  add_foreign_key "body_weights", "users"
  add_foreign_key "exercises", "users"
  add_foreign_key "planned_sets", "exercises"
  add_foreign_key "planned_sets", "planned_workouts"
  add_foreign_key "planned_workouts", "programs"
  add_foreign_key "programs", "users"
  add_foreign_key "sessions", "users"
  add_foreign_key "workout_sets", "exercises"
  add_foreign_key "workout_sets", "workouts"
  add_foreign_key "workouts", "planned_workouts"
  add_foreign_key "workouts", "users"
end
