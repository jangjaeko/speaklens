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

ActiveRecord::Schema[8.1].define(version: 2026_12_04_000825) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.string "service_name", null: false
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "analyses", force: :cascade do |t|
    t.bigint "recording_id", null: false
    t.string "status", default: "pending", null: false
    t.jsonb "word_stats", default: {}, null: false
    t.jsonb "habit_stats", default: {}, null: false
    t.jsonb "suggestions", default: [], null: false
    t.text "summary"
    t.string "error_message"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["recording_id"], name: "index_analyses_on_recording_id", unique: true
  end

  create_table "corrections", force: :cascade do |t|
    t.bigint "analysis_id", null: false
    t.bigint "utterance_id", null: false
    t.text "original", null: false
    t.text "corrected", null: false
    t.text "explanation", null: false
    t.string "category", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["analysis_id"], name: "index_corrections_on_analysis_id"
    t.index ["utterance_id"], name: "index_corrections_on_utterance_id"
  end

  create_table "recordings", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "status", default: "uploaded", null: false
    t.string "error_message"
    t.string "stt_request_id"
    t.decimal "duration_seconds", precision: 8, scale: 2
    t.integer "my_speaker"
    t.datetime "consent_confirmed_at", null: false
    t.boolean "delete_audio_after_transcription", default: true, null: false
    t.boolean "discard_others_utterances", default: true, null: false
    t.datetime "audio_deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "recovery_attempts", default: 0, null: false
    t.index ["status", "updated_at"], name: "index_recordings_on_status_and_updated_at"
    t.index ["user_id", "created_at"], name: "index_recordings_on_user_id_and_created_at"
    t.index ["user_id"], name: "index_recordings_on_user_id"
  end

  create_table "sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email_address", null: false
    t.string "password_digest", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "max_recording_minutes", default: 5, null: false
    t.index ["email_address"], name: "index_users_on_email_address", unique: true
  end

  create_table "utterances", force: :cascade do |t|
    t.bigint "recording_id", null: false
    t.integer "speaker", null: false
    t.text "text", null: false
    t.integer "start_ms", null: false
    t.integer "end_ms", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["recording_id", "start_ms"], name: "index_utterances_on_recording_id_and_start_ms"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "analyses", "recordings"
  add_foreign_key "corrections", "analyses", on_delete: :cascade
  add_foreign_key "corrections", "utterances", on_delete: :cascade
  add_foreign_key "recordings", "users"
  add_foreign_key "sessions", "users"
  add_foreign_key "utterances", "recordings"
end
