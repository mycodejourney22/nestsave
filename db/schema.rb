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

ActiveRecord::Schema[7.1].define(version: 2026_12_21_090002) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pgcrypto"
  enable_extension "plpgsql"

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", null: false
    t.uuid "record_id", null: false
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

  create_table "advance_repayment_schedules", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "salary_advance_id", null: false
    t.integer "instalment_number", null: false
    t.decimal "amount", precision: 12, scale: 2, null: false
    t.date "due_date", null: false
    t.string "status", default: "pending", null: false
    t.datetime "paid_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["due_date"], name: "index_advance_repayment_schedules_on_due_date"
    t.index ["salary_advance_id", "instalment_number"], name: "idx_repayment_schedule_unique", unique: true
    t.index ["salary_advance_id"], name: "index_advance_repayment_schedules_on_salary_advance_id"
    t.index ["status"], name: "index_advance_repayment_schedules_on_status"
  end

  create_table "application_notes", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "job_application_id", null: false
    t.uuid "author_id"
    t.text "body", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["job_application_id"], name: "index_application_notes_on_job_application_id"
  end

  create_table "application_stage_changes", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "job_application_id", null: false
    t.string "from_stage"
    t.string "to_stage", null: false
    t.uuid "changed_by"
    t.text "note"
    t.datetime "created_at", null: false
    t.index ["job_application_id"], name: "index_application_stage_changes_on_job_application_id"
  end

  create_table "bank_details", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "employee_profile_id", null: false
    t.string "bank_name", null: false
    t.string "account_name", null: false
    t.string "account_number", null: false
    t.string "sort_code", null: false
    t.boolean "active", default: true, null: false
    t.uuid "recorded_by", null: false
    t.datetime "created_at", null: false
    t.index ["employee_profile_id", "active"], name: "index_bank_details_on_employee_profile_id_and_active"
    t.index ["employee_profile_id"], name: "index_bank_details_on_employee_profile_id"
  end

  create_table "candidates", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "company_id", null: false
    t.string "first_name", null: false
    t.string "last_name", null: false
    t.string "email", null: false
    t.string "phone"
    t.string "location"
    t.string "linkedin_url"
    t.datetime "consent_given_at"
    t.date "retain_until"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "company_id, lower((email)::text)", name: "index_candidates_on_company_and_lower_email", unique: true, where: "(deleted_at IS NULL)"
    t.index ["company_id"], name: "index_candidates_on_company_id"
    t.index ["deleted_at"], name: "index_candidates_on_deleted_at"
    t.index ["retain_until"], name: "index_candidates_on_retain_until"
  end

  create_table "check_in_reminders", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "company_id", null: false
    t.uuid "check_in_id"
    t.string "kind", null: false
    t.date "sent_on", null: false
    t.datetime "created_at", null: false
    t.index ["check_in_id", "kind", "sent_on"], name: "index_check_in_reminders_once_a_day", unique: true, where: "(check_in_id IS NOT NULL)"
    t.index ["company_id", "kind", "sent_on"], name: "index_check_in_reminders_company_once_a_day", unique: true, where: "(check_in_id IS NULL)"
    t.index ["company_id"], name: "index_check_in_reminders_on_company_id"
  end

  create_table "check_ins", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "company_id", null: false
    t.uuid "manager_membership_id", null: false
    t.uuid "report_membership_id", null: false
    t.date "month", null: false
    t.string "status", default: "due", null: false
    t.date "held_on"
    t.string "format"
    t.text "going_well"
    t.text "blockers"
    t.text "feedback_given"
    t.text "recognition_given"
    t.text "agreed_actions"
    t.text "private_note"
    t.uuid "key_result_ids", default: [], null: false, array: true
    t.datetime "logged_at"
    t.uuid "logged_by"
    t.datetime "confirmed_at"
    t.datetime "disputed_at"
    t.text "dispute_note"
    t.datetime "missed_at"
    t.text "cancelled_reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.index ["company_id", "month", "status"], name: "index_check_ins_on_company_id_and_month_and_status"
    t.index ["manager_membership_id", "month"], name: "index_check_ins_on_manager_membership_id_and_month"
    t.index ["report_membership_id", "month"], name: "index_check_ins_one_per_report_per_month", unique: true, where: "(deleted_at IS NULL)"
  end

  create_table "companies", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "name", null: false
    t.string "slug", null: false
    t.string "payroll_email", null: false
    t.string "timezone", default: "UTC", null: false
    t.integer "payroll_day", default: 25, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.string "country"
    t.string "currency"
    t.string "currency_symbol"
    t.boolean "careers_page_enabled", default: false, null: false
    t.text "careers_intro"
    t.integer "candidate_retention_months", default: 6, null: false
    t.uuid "owner_membership_id"
    t.integer "check_in_reminder_day", default: 20, null: false
    t.boolean "check_ins_enabled", default: true, null: false
    t.date "check_ins_start_on"
    t.index ["deleted_at"], name: "index_companies_on_deleted_at"
    t.index ["owner_membership_id"], name: "index_companies_on_owner_membership_id"
    t.index ["slug"], name: "index_companies_on_slug", unique: true
  end

  create_table "company_feedback_responses", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "review_cycle_id", null: false
    t.uuid "company_id", null: false
    t.uuid "team_id"
    t.integer "recommend_score"
    t.text "recommend_reason"
    t.text "likes_most"
    t.text "likes_least"
    t.string "has_tools"
    t.text "tools_missing"
    t.text "management_suggestions"
    t.integer "feels_informed"
    t.string "sees_self_here_next_year"
    t.index ["company_id"], name: "index_company_feedback_responses_on_company_id"
    t.index ["review_cycle_id"], name: "index_company_feedback_responses_on_review_cycle_id"
    t.index ["team_id"], name: "index_company_feedback_responses_on_team_id"
  end

  create_table "company_memberships", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id"
    t.uuid "company_id", null: false
    t.string "role", default: "employee", null: false
    t.string "status", default: "active", null: false
    t.uuid "invited_by"
    t.datetime "joined_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.string "invited_name"
    t.string "invited_email"
    t.string "invitation_token"
    t.datetime "invitation_sent_at"
    t.datetime "invitation_accepted_at"
    t.uuid "team_id"
    t.string "leaving_reason"
    t.uuid "reports_to_id"
    t.index ["company_id"], name: "index_company_memberships_on_company_id"
    t.index ["deleted_at"], name: "index_company_memberships_on_deleted_at"
    t.index ["invitation_token"], name: "index_company_memberships_on_invitation_token", unique: true, where: "(invitation_token IS NOT NULL)"
    t.index ["invited_email"], name: "index_company_memberships_on_invited_email"
    t.index ["reports_to_id"], name: "index_company_memberships_on_reports_to_id"
    t.index ["role"], name: "index_company_memberships_on_role"
    t.index ["status"], name: "index_company_memberships_on_status"
    t.index ["team_id"], name: "index_company_memberships_on_team_id"
    t.index ["user_id", "company_id"], name: "index_company_memberships_on_user_id_and_company_id", unique: true, where: "(deleted_at IS NULL)"
    t.index ["user_id"], name: "index_company_memberships_on_user_id"
  end

  create_table "departments", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "company_id", null: false
    t.string "name", null: false
    t.string "color", default: "#1D9E75"
    t.boolean "active", default: true, null: false
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["company_id", "name"], name: "index_departments_on_company_id_and_name", unique: true, where: "(deleted_at IS NULL)"
    t.index ["company_id"], name: "index_departments_on_company_id"
    t.index ["deleted_at"], name: "index_departments_on_deleted_at"
  end

  create_table "documents", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "employee_profile_id", null: false
    t.string "title", null: false
    t.string "category", default: "other", null: false
    t.text "notes"
    t.uuid "uploaded_by", null: false
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.index ["deleted_at"], name: "index_documents_on_deleted_at"
    t.index ["employee_profile_id"], name: "index_documents_on_employee_profile_id"
  end

  create_table "emergency_contacts", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "employee_profile_id", null: false
    t.string "full_name", null: false
    t.string "relationship", null: false
    t.string "phone", null: false
    t.string "email"
    t.boolean "primary", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["employee_profile_id"], name: "index_emergency_contacts_on_employee_profile_id"
  end

  create_table "employee_profiles", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "company_membership_id", null: false
    t.string "employee_number", null: false
    t.string "preferred_name"
    t.string "gender"
    t.date "date_of_birth"
    t.string "phone"
    t.string "personal_email"
    t.string "employment_type", default: "full_time", null: false
    t.string "department"
    t.string "job_title"
    t.date "employment_start_date", null: false
    t.date "employment_end_date"
    t.string "right_to_work_status"
    t.date "right_to_work_expiry"
    t.string "address_line_1"
    t.string "address_line_2"
    t.string "city"
    t.string "postcode"
    t.string "country", default: "United Kingdom"
    t.string "nationality"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "department_id"
    t.uuid "team_id"
    t.index ["company_membership_id"], name: "index_employee_profiles_on_company_membership_id", unique: true
    t.index ["deleted_at"], name: "index_employee_profiles_on_deleted_at"
    t.index ["department_id"], name: "index_employee_profiles_on_department_id"
    t.index ["employee_number"], name: "index_employee_profiles_on_employee_number", unique: true
    t.index ["team_id"], name: "index_employee_profiles_on_team_id"
  end

  create_table "employee_references", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "employee_profile_id", null: false
    t.string "referee_name", null: false
    t.string "organisation"
    t.string "relationship", null: false
    t.string "email"
    t.string "phone"
    t.string "status", default: "not_requested", null: false
    t.date "requested_on"
    t.date "received_on"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["employee_profile_id"], name: "index_employee_references_on_employee_profile_id"
    t.index ["status"], name: "index_employee_references_on_status"
  end

  create_table "employment_histories", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "employee_profile_id", null: false
    t.string "company_name", null: false
    t.string "job_title", null: false
    t.date "start_date", null: false
    t.date "end_date"
    t.string "location"
    t.string "reason_for_leaving"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["employee_profile_id"], name: "index_employment_histories_on_employee_profile_id"
  end

  create_table "hiring_needs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "review_cycle_id", null: false
    t.uuid "company_id", null: false
    t.uuid "team_id"
    t.string "role_title", null: false
    t.string "reason", null: false
    t.text "notes"
    t.uuid "created_by"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["company_id"], name: "index_hiring_needs_on_company_id"
    t.index ["review_cycle_id"], name: "index_hiring_needs_on_review_cycle_id"
    t.index ["team_id"], name: "index_hiring_needs_on_team_id"
  end

  create_table "interviews", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "job_application_id", null: false
    t.datetime "scheduled_at", null: false
    t.string "mode", default: "video", null: false
    t.string "location_or_link"
    t.uuid "interviewer_id"
    t.text "feedback"
    t.integer "score"
    t.string "recommendation"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["interviewer_id"], name: "index_interviews_on_interviewer_id"
    t.index ["job_application_id"], name: "index_interviews_on_job_application_id"
    t.check_constraint "score IS NULL OR score >= 1 AND score <= 5", name: "interviews_score_range"
  end

  create_table "job_applications", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "company_id", null: false
    t.uuid "candidate_id", null: false
    t.uuid "job_opening_id"
    t.uuid "employee_profile_id"
    t.text "cover_letter"
    t.string "source", default: "careers_page", null: false
    t.string "source_detail"
    t.string "stage", default: "new", null: false
    t.datetime "stage_changed_at", null: false
    t.string "rejection_reason"
    t.text "rejection_note"
    t.integer "rating"
    t.uuid "added_by"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "team_id"
    t.index ["candidate_id"], name: "index_job_applications_on_candidate_id"
    t.index ["company_id", "stage"], name: "index_job_applications_on_company_id_and_stage"
    t.index ["company_id"], name: "index_job_applications_on_company_id"
    t.index ["deleted_at"], name: "index_job_applications_on_deleted_at"
    t.index ["employee_profile_id"], name: "index_job_applications_on_employee_profile_id"
    t.index ["job_opening_id", "candidate_id"], name: "index_job_applications_on_opening_and_candidate", unique: true, where: "((job_opening_id IS NOT NULL) AND (deleted_at IS NULL))"
    t.index ["job_opening_id"], name: "index_job_applications_on_job_opening_id"
    t.index ["team_id"], name: "index_job_applications_on_team_id"
    t.check_constraint "rating IS NULL OR rating >= 1 AND rating <= 5", name: "job_applications_rating_range"
  end

  create_table "job_opening_teams", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "job_opening_id", null: false
    t.uuid "team_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["job_opening_id", "team_id"], name: "index_job_opening_teams_on_job_opening_id_and_team_id", unique: true
    t.index ["team_id"], name: "index_job_opening_teams_on_team_id"
  end

  create_table "job_openings", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "company_id", null: false
    t.uuid "department_id"
    t.uuid "hiring_need_id"
    t.uuid "hiring_manager_id"
    t.string "title", null: false
    t.string "employment_type"
    t.integer "positions_count", default: 1, null: false
    t.string "location"
    t.string "work_arrangement", default: "on_site", null: false
    t.decimal "salary_min", precision: 12, scale: 2
    t.decimal "salary_max", precision: 12, scale: 2
    t.string "salary_period", default: "year", null: false
    t.boolean "salary_visible", default: false, null: false
    t.string "summary", limit: 280
    t.text "description"
    t.text "responsibilities"
    t.text "requirements"
    t.text "nice_to_have"
    t.text "benefits"
    t.date "closes_on"
    t.string "cover_letter_mode", default: "optional", null: false
    t.string "slug", null: false
    t.string "status", default: "draft", null: false
    t.datetime "opened_at"
    t.datetime "closed_at"
    t.uuid "created_by"
    t.uuid "updated_by"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "all_teams", default: false, null: false
    t.index ["company_id", "slug"], name: "index_job_openings_on_company_and_slug", unique: true, where: "(deleted_at IS NULL)"
    t.index ["company_id", "status"], name: "index_job_openings_on_company_id_and_status"
    t.index ["company_id"], name: "index_job_openings_on_company_id"
    t.index ["deleted_at"], name: "index_job_openings_on_deleted_at"
    t.index ["department_id"], name: "index_job_openings_on_department_id"
    t.index ["hiring_need_id"], name: "index_job_openings_on_hiring_need_id"
    t.check_constraint "positions_count >= 1", name: "job_openings_positions_count_positive"
  end

  create_table "key_result_check_ins", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "key_result_id", null: false
    t.uuid "company_id", null: false
    t.uuid "membership_id", null: false
    t.decimal "previous_value", precision: 14, scale: 2
    t.decimal "value", precision: 14, scale: 2
    t.boolean "completed"
    t.string "confidence", null: false
    t.text "note"
    t.datetime "created_at", null: false
    t.index ["company_id"], name: "index_key_result_check_ins_on_company_id"
    t.index ["key_result_id", "created_at"], name: "index_key_result_check_ins_on_key_result_id_and_created_at"
    t.index ["key_result_id"], name: "index_key_result_check_ins_on_key_result_id"
    t.index ["membership_id"], name: "index_key_result_check_ins_on_membership_id"
  end

  create_table "key_results", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "objective_id", null: false
    t.uuid "company_id", null: false
    t.string "title", null: false
    t.string "metric_type", default: "number", null: false
    t.decimal "start_value", precision: 14, scale: 2
    t.decimal "target_value", precision: 14, scale: 2
    t.decimal "current_value", precision: 14, scale: 2
    t.string "unit"
    t.boolean "completed", default: false, null: false
    t.string "confidence", default: "on_track", null: false
    t.decimal "progress", precision: 5, scale: 2, default: "0.0", null: false
    t.integer "position", default: 0, null: false
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["company_id"], name: "index_key_results_on_company_id"
    t.index ["objective_id"], name: "index_key_results_on_objective_id"
  end

  create_table "leave_balances", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "employee_profile_id", null: false
    t.uuid "leave_type_id", null: false
    t.integer "year", null: false
    t.decimal "total_days", precision: 5, scale: 1, default: "0.0", null: false
    t.decimal "accrued_days", precision: 5, scale: 1, default: "0.0", null: false
    t.decimal "used_days", precision: 5, scale: 1, default: "0.0", null: false
    t.decimal "override_days", precision: 5, scale: 1, default: "0.0", null: false
    t.uuid "overridden_by"
    t.datetime "overridden_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["employee_profile_id", "leave_type_id", "year"], name: "idx_leave_balances_unique", unique: true
    t.index ["employee_profile_id"], name: "index_leave_balances_on_employee_profile_id"
    t.index ["leave_type_id"], name: "index_leave_balances_on_leave_type_id"
  end

  create_table "leave_requests", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "employee_profile_id", null: false
    t.uuid "leave_type_id", null: false
    t.uuid "leave_balance_id"
    t.date "start_date", null: false
    t.date "end_date", null: false
    t.integer "total_days", null: false
    t.text "reason"
    t.string "status", default: "pending", null: false
    t.uuid "reviewed_by"
    t.text "review_note"
    t.datetime "requested_at", null: false
    t.datetime "reviewed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "manager_reviewed_by"
    t.datetime "manager_reviewed_at"
    t.index ["employee_profile_id"], name: "index_leave_requests_on_employee_profile_id"
    t.index ["leave_balance_id"], name: "index_leave_requests_on_leave_balance_id"
    t.index ["leave_type_id"], name: "index_leave_requests_on_leave_type_id"
    t.index ["start_date"], name: "index_leave_requests_on_start_date"
    t.index ["status"], name: "index_leave_requests_on_status"
  end

  create_table "leave_types", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "company_id", null: false
    t.string "name", null: false
    t.string "category", null: false
    t.integer "default_days", default: 0, null: false
    t.boolean "requires_balance", default: true, null: false
    t.boolean "accrues_monthly", default: false, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["company_id", "name"], name: "index_leave_types_on_company_id_and_name", unique: true
    t.index ["company_id"], name: "index_leave_types_on_company_id"
  end

  create_table "notifications", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "user_id", null: false
    t.string "notifiable_type"
    t.uuid "notifiable_id"
    t.string "channel", default: "email", null: false
    t.string "event"
    t.boolean "sent", default: false, null: false
    t.datetime "sent_at"
    t.boolean "read", default: false, null: false
    t.datetime "read_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.uuid "company_id"
    t.string "title"
    t.string "body"
    t.string "link"
    t.string "category"
    t.index ["company_id"], name: "index_notifications_on_company_id"
    t.index ["notifiable_type", "notifiable_id"], name: "index_notifications_on_notifiable_type_and_notifiable_id"
    t.index ["sent"], name: "index_notifications_on_sent"
    t.index ["user_id", "read"], name: "index_notifications_on_user_id_and_read"
    t.index ["user_id"], name: "index_notifications_on_user_id"
  end

  create_table "objectives", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "company_id", null: false
    t.uuid "okr_period_id", null: false
    t.string "level", null: false
    t.uuid "owner_membership_id", null: false
    t.uuid "parent_objective_id"
    t.string "title", null: false
    t.text "description"
    t.string "status", default: "draft", null: false
    t.decimal "progress", precision: 5, scale: 2, default: "0.0", null: false
    t.integer "position", default: 0, null: false
    t.datetime "completed_at"
    t.uuid "created_by"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["company_id", "okr_period_id", "level", "status"], name: "idx_on_company_id_okr_period_id_level_status_47dadd3337"
    t.index ["company_id"], name: "index_objectives_on_company_id"
    t.index ["okr_period_id"], name: "index_objectives_on_okr_period_id"
    t.index ["owner_membership_id", "okr_period_id"], name: "index_objectives_on_owner_membership_id_and_okr_period_id"
    t.index ["owner_membership_id"], name: "index_objectives_on_owner_membership_id"
    t.index ["parent_objective_id"], name: "index_objectives_on_parent_objective_id"
  end

  create_table "okr_periods", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "company_id", null: false
    t.string "name", null: false
    t.date "starts_on", null: false
    t.date "ends_on", null: false
    t.string "status", default: "open", null: false
    t.datetime "closed_at"
    t.uuid "created_by"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["company_id", "name"], name: "index_okr_periods_on_company_id_and_name", unique: true, where: "(deleted_at IS NULL)"
    t.index ["company_id"], name: "index_okr_periods_on_company_id"
    t.check_constraint "ends_on > starts_on", name: "okr_periods_ends_after_start"
  end

  create_table "payroll_entries", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "payroll_run_id", null: false
    t.uuid "employee_profile_id", null: false
    t.decimal "base_salary", precision: 14, scale: 2, null: false
    t.decimal "total_earnings", precision: 14, scale: 2, default: "0.0", null: false
    t.decimal "total_deductions", precision: 14, scale: 2, default: "0.0", null: false
    t.decimal "net_pay", precision: 14, scale: 2, default: "0.0", null: false
    t.boolean "locked", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["employee_profile_id"], name: "index_payroll_entries_on_employee_profile_id"
    t.index ["payroll_run_id", "employee_profile_id"], name: "idx_payroll_entries_unique", unique: true
    t.index ["payroll_run_id"], name: "index_payroll_entries_on_payroll_run_id"
  end

  create_table "payroll_items", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "payroll_entry_id", null: false
    t.string "category", null: false
    t.string "item_type", null: false
    t.string "label", null: false
    t.decimal "amount", precision: 14, scale: 2, default: "0.0", null: false
    t.string "notes"
    t.boolean "auto_generated", default: false, null: false
    t.boolean "editable", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["payroll_entry_id", "item_type"], name: "index_payroll_items_on_payroll_entry_id_and_item_type"
    t.index ["payroll_entry_id"], name: "index_payroll_items_on_payroll_entry_id"
  end

  create_table "payroll_runs", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "company_id", null: false
    t.integer "month", null: false
    t.integer "year", null: false
    t.string "status", default: "draft", null: false
    t.uuid "created_by", null: false
    t.uuid "finalised_by"
    t.datetime "finalised_at"
    t.datetime "payslips_sent_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["company_id", "month", "year"], name: "idx_payroll_runs_unique", unique: true
    t.index ["company_id"], name: "index_payroll_runs_on_company_id"
  end

  create_table "performance_review_scores", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "performance_review_id", null: false
    t.string "criterion", null: false
    t.integer "score", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["performance_review_id", "criterion"], name: "index_performance_review_scores_on_review_and_criterion", unique: true
    t.check_constraint "score >= 1 AND score <= 5", name: "performance_review_scores_score_range"
  end

  create_table "performance_reviews", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "review_cycle_id", null: false
    t.uuid "company_id", null: false
    t.uuid "employee_profile_id", null: false
    t.uuid "reviewer_id"
    t.uuid "signed_off_by"
    t.datetime "signed_off_at"
    t.datetime "submitted_at"
    t.string "status", default: "not_started", null: false
    t.decimal "overall_score", precision: 3, scale: 2
    t.text "strengths"
    t.text "weaknesses"
    t.string "recommendation"
    t.text "training_needed"
    t.text "justification"
    t.text "follow_up"
    t.text "reopen_note"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["company_id", "status"], name: "index_performance_reviews_on_company_id_and_status"
    t.index ["company_id"], name: "index_performance_reviews_on_company_id"
    t.index ["deleted_at"], name: "index_performance_reviews_on_deleted_at"
    t.index ["employee_profile_id"], name: "index_performance_reviews_on_employee_profile_id"
    t.index ["review_cycle_id", "employee_profile_id"], name: "index_performance_reviews_on_cycle_and_profile", unique: true
    t.index ["review_cycle_id"], name: "index_performance_reviews_on_review_cycle_id"
  end

  create_table "probation_extensions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "probation_id", null: false
    t.uuid "company_id", null: false
    t.integer "months", null: false
    t.date "previous_ends_on", null: false
    t.date "new_ends_on", null: false
    t.text "reason", null: false
    t.uuid "extended_by"
    t.datetime "created_at", null: false
    t.index ["company_id"], name: "index_probation_extensions_on_company_id"
    t.index ["probation_id"], name: "index_probation_extensions_on_probation_id"
  end

  create_table "probation_reminders", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "company_id", null: false
    t.uuid "probation_id", null: false
    t.uuid "probation_review_id"
    t.string "kind", null: false
    t.date "sent_on", null: false
    t.datetime "created_at", null: false
    t.index ["company_id"], name: "index_probation_reminders_on_company_id"
    t.index ["probation_id", "probation_review_id", "kind", "sent_on"], name: "index_probation_reminders_once_a_day", unique: true, nulls_not_distinct: true
    t.index ["probation_id"], name: "index_probation_reminders_on_probation_id"
    t.index ["probation_review_id"], name: "index_probation_reminders_on_probation_review_id"
  end

  create_table "probation_reviews", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "probation_id", null: false
    t.uuid "company_id", null: false
    t.uuid "employee_profile_id", null: false
    t.integer "month_number", null: false
    t.boolean "final", default: false, null: false
    t.date "due_on", null: false
    t.string "status", default: "upcoming", null: false
    t.uuid "reviewer_id"
    t.datetime "submitted_at"
    t.uuid "hr_acknowledged_by"
    t.datetime "hr_acknowledged_at"
    t.integer "rating_quality"
    t.integer "rating_reliability"
    t.integer "rating_attitude"
    t.integer "rating_learning"
    t.integer "rating_conduct"
    t.string "progress"
    t.text "going_well"
    t.text "concerns"
    t.text "support_actions"
    t.string "recommendation"
    t.integer "recommended_extension_months"
    t.text "justification"
    t.text "reopen_note"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["company_id", "status", "due_on"], name: "index_probation_reviews_on_company_id_and_status_and_due_on"
    t.index ["company_id"], name: "index_probation_reviews_on_company_id"
    t.index ["employee_profile_id"], name: "index_probation_reviews_on_employee_profile_id"
    t.index ["probation_id", "month_number"], name: "index_probation_reviews_on_probation_id_and_month_number", unique: true
    t.index ["probation_id"], name: "index_probation_reviews_on_probation_id"
  end

  create_table "probations", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "company_id", null: false
    t.uuid "employee_profile_id", null: false
    t.date "starts_on", null: false
    t.date "original_ends_on", null: false
    t.date "ends_on", null: false
    t.string "status", default: "in_progress", null: false
    t.uuid "decided_by"
    t.datetime "decided_at"
    t.text "decision_note"
    t.boolean "confirmed_without_final_review", default: false, null: false
    t.uuid "created_by"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["company_id", "status"], name: "index_probations_on_company_id_and_status"
    t.index ["company_id"], name: "index_probations_on_company_id"
    t.index ["employee_profile_id"], name: "index_probations_on_employee_profile_id"
    t.index ["employee_profile_id"], name: "index_probations_one_open_per_employee", unique: true, where: "(((status)::text = ANY (ARRAY[('in_progress'::character varying)::text, ('extended'::character varying)::text])) AND (deleted_at IS NULL))"
  end

  create_table "review_cycles", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "company_id", null: false
    t.string "name", null: false
    t.date "period_start", null: false
    t.date "period_end", null: false
    t.date "manager_due_on", null: false
    t.string "status", default: "draft", null: false
    t.uuid "created_by"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.date "self_assessment_due_on"
    t.index ["company_id", "name"], name: "index_review_cycles_on_company_and_name", unique: true, where: "(deleted_at IS NULL)"
    t.index ["company_id"], name: "index_review_cycles_on_company_id"
    t.index ["deleted_at"], name: "index_review_cycles_on_deleted_at"
  end

  create_table "rota_entries", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "rota_id", null: false
    t.uuid "employee_profile_id", null: false
    t.date "work_date", null: false
    t.time "start_time"
    t.time "end_time"
    t.string "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["employee_profile_id"], name: "index_rota_entries_on_employee_profile_id"
    t.index ["rota_id", "employee_profile_id", "work_date"], name: "idx_rota_entries_unique", unique: true
    t.index ["rota_id"], name: "index_rota_entries_on_rota_id"
  end

  create_table "rotas", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "team_id", null: false
    t.uuid "created_by", null: false
    t.date "week_start", null: false
    t.date "week_end", null: false
    t.string "status", default: "draft", null: false
    t.datetime "published_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["team_id", "week_start"], name: "index_rotas_on_team_id_and_week_start", unique: true
    t.index ["team_id"], name: "index_rotas_on_team_id"
  end

  create_table "salary_advances", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "company_membership_id", null: false
    t.decimal "amount", precision: 12, scale: 2, null: false
    t.text "reason", null: false
    t.integer "repayment_months", null: false
    t.decimal "monthly_instalment", precision: 12, scale: 2, null: false
    t.string "status", default: "pending", null: false
    t.uuid "reviewed_by"
    t.text "review_note"
    t.datetime "applied_at", null: false
    t.datetime "reviewed_at"
    t.datetime "disbursed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.index ["company_membership_id"], name: "index_salary_advances_on_company_membership_id"
    t.index ["deleted_at"], name: "index_salary_advances_on_deleted_at"
    t.index ["status"], name: "index_salary_advances_on_status"
  end

  create_table "salary_histories", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "employee_profile_id", null: false
    t.decimal "amount", precision: 12, scale: 2, null: false
    t.string "currency", default: "GBP", null: false
    t.string "reason"
    t.date "effective_date", null: false
    t.uuid "changed_by", null: false
    t.text "notes"
    t.datetime "created_at", null: false
    t.index ["effective_date"], name: "index_salary_histories_on_effective_date"
    t.index ["employee_profile_id"], name: "index_salary_histories_on_employee_profile_id"
  end

  create_table "savings_plans", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "company_membership_id", null: false
    t.string "name", null: false
    t.decimal "monthly_amount", precision: 12, scale: 2, null: false
    t.integer "duration_months", null: false
    t.date "start_date", null: false
    t.date "maturity_date", null: false
    t.string "status", default: "pending", null: false
    t.decimal "total_saved", precision: 12, scale: 2, default: "0.0", null: false
    t.text "notes"
    t.uuid "approved_by"
    t.datetime "approved_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.index ["company_membership_id"], name: "index_savings_plans_on_company_membership_id"
    t.index ["deleted_at"], name: "index_savings_plans_on_deleted_at"
    t.index ["status"], name: "index_savings_plans_on_status"
  end

  create_table "self_assessment_scores", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "self_assessment_id", null: false
    t.string "criterion", null: false
    t.integer "score", null: false
    t.text "comment"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["self_assessment_id", "criterion"], name: "index_self_assessment_scores_on_assessment_and_criterion", unique: true
    t.index ["self_assessment_id"], name: "index_self_assessment_scores_on_self_assessment_id"
  end

  create_table "self_assessments", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "review_cycle_id", null: false
    t.uuid "company_id", null: false
    t.uuid "employee_profile_id", null: false
    t.string "status", default: "not_started", null: false
    t.datetime "submitted_at"
    t.datetime "reopened_at"
    t.uuid "reopened_by"
    t.text "reopen_note"
    t.boolean "company_feedback_submitted", default: false, null: false
    t.text "standout_moment"
    t.text "proudest_work"
    t.text "learned"
    t.text "biggest_challenge"
    t.text "frustrations"
    t.text "do_differently"
    t.text "previous_goals_review"
    t.string "previous_goals_outcome"
    t.string "workload"
    t.integer "role_clarity"
    t.integer "feels_recognised"
    t.integer "work_life_balance"
    t.text "outside_work_note"
    t.integer "manager_support"
    t.string "feedback_frequency"
    t.text "manager_one_thing"
    t.uuid "shout_out_employee_profile_id"
    t.text "shout_out_reason"
    t.text "goals"
    t.text "skills_to_develop"
    t.text "career_direction"
    t.string "interested_in_more_responsibility"
    t.text "support_needed"
    t.text "discuss_in_one_to_one"
    t.decimal "overall_self_score", precision: 3, scale: 2
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["company_id", "status"], name: "index_self_assessments_on_company_id_and_status"
    t.index ["company_id"], name: "index_self_assessments_on_company_id"
    t.index ["employee_profile_id"], name: "index_self_assessments_on_employee_profile_id"
    t.index ["review_cycle_id", "employee_profile_id"], name: "index_self_assessments_on_cycle_and_profile", unique: true
    t.index ["review_cycle_id"], name: "index_self_assessments_on_review_cycle_id"
  end

  create_table "teams", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "company_id", null: false
    t.string "name", null: false
    t.string "description"
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.index ["company_id", "name"], name: "index_teams_on_company_id_and_name", unique: true, where: "(deleted_at IS NULL)"
    t.index ["company_id"], name: "index_teams_on_company_id"
    t.index ["deleted_at"], name: "index_teams_on_deleted_at"
  end

  create_table "transactions", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "company_membership_id", null: false
    t.string "reference_type", null: false
    t.uuid "reference_id", null: false
    t.string "kind", null: false
    t.decimal "amount", precision: 12, scale: 2, null: false
    t.string "status", default: "completed", null: false
    t.text "description"
    t.date "period_month", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["company_membership_id"], name: "index_transactions_on_company_membership_id"
    t.index ["kind"], name: "index_transactions_on_kind"
    t.index ["period_month"], name: "index_transactions_on_period_month"
    t.index ["reference_type", "reference_id"], name: "index_transactions_on_reference_type_and_reference_id"
  end

  create_table "users", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.string "full_name", null: false
    t.string "email", null: false
    t.string "encrypted_password", default: "", null: false
    t.integer "sign_in_count", default: 0, null: false
    t.datetime "current_sign_in_at"
    t.datetime "last_sign_in_at"
    t.string "current_sign_in_ip"
    t.string "last_sign_in_ip"
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.datetime "remember_created_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "deleted_at"
    t.index ["deleted_at"], name: "index_users_on_deleted_at"
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
  end

  create_table "withdrawal_requests", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.uuid "savings_plan_id", null: false
    t.uuid "company_membership_id", null: false
    t.decimal "amount", precision: 12, scale: 2, null: false
    t.text "reason"
    t.string "status", default: "pending", null: false
    t.uuid "reviewed_by"
    t.text "review_note"
    t.datetime "requested_at", null: false
    t.datetime "reviewed_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["company_membership_id"], name: "index_withdrawal_requests_on_company_membership_id"
    t.index ["savings_plan_id"], name: "index_withdrawal_requests_on_savings_plan_id"
    t.index ["status"], name: "index_withdrawal_requests_on_status"
  end

  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "advance_repayment_schedules", "salary_advances"
  add_foreign_key "application_notes", "job_applications"
  add_foreign_key "application_notes", "users", column: "author_id"
  add_foreign_key "application_stage_changes", "job_applications"
  add_foreign_key "application_stage_changes", "users", column: "changed_by"
  add_foreign_key "bank_details", "employee_profiles"
  add_foreign_key "bank_details", "users", column: "recorded_by"
  add_foreign_key "candidates", "companies"
  add_foreign_key "check_in_reminders", "check_ins"
  add_foreign_key "check_in_reminders", "companies"
  add_foreign_key "check_ins", "companies"
  add_foreign_key "check_ins", "company_memberships", column: "manager_membership_id"
  add_foreign_key "check_ins", "company_memberships", column: "report_membership_id"
  add_foreign_key "check_ins", "users", column: "logged_by"
  add_foreign_key "companies", "company_memberships", column: "owner_membership_id", on_delete: :nullify
  add_foreign_key "company_feedback_responses", "companies"
  add_foreign_key "company_feedback_responses", "review_cycles"
  add_foreign_key "company_feedback_responses", "teams"
  add_foreign_key "company_memberships", "companies"
  add_foreign_key "company_memberships", "company_memberships", column: "reports_to_id", on_delete: :nullify
  add_foreign_key "company_memberships", "teams"
  add_foreign_key "company_memberships", "users"
  add_foreign_key "company_memberships", "users", column: "invited_by"
  add_foreign_key "departments", "companies"
  add_foreign_key "documents", "employee_profiles"
  add_foreign_key "documents", "users", column: "uploaded_by"
  add_foreign_key "emergency_contacts", "employee_profiles"
  add_foreign_key "employee_profiles", "company_memberships"
  add_foreign_key "employee_profiles", "departments"
  add_foreign_key "employee_profiles", "teams"
  add_foreign_key "employee_references", "employee_profiles"
  add_foreign_key "employment_histories", "employee_profiles"
  add_foreign_key "hiring_needs", "companies"
  add_foreign_key "hiring_needs", "review_cycles"
  add_foreign_key "hiring_needs", "teams"
  add_foreign_key "hiring_needs", "users", column: "created_by"
  add_foreign_key "interviews", "job_applications"
  add_foreign_key "interviews", "users", column: "interviewer_id"
  add_foreign_key "job_applications", "candidates"
  add_foreign_key "job_applications", "companies"
  add_foreign_key "job_applications", "employee_profiles"
  add_foreign_key "job_applications", "job_openings"
  add_foreign_key "job_applications", "teams"
  add_foreign_key "job_applications", "users", column: "added_by"
  add_foreign_key "job_opening_teams", "job_openings"
  add_foreign_key "job_opening_teams", "teams"
  add_foreign_key "job_openings", "companies"
  add_foreign_key "job_openings", "departments"
  add_foreign_key "job_openings", "hiring_needs"
  add_foreign_key "job_openings", "users", column: "created_by"
  add_foreign_key "job_openings", "users", column: "hiring_manager_id"
  add_foreign_key "job_openings", "users", column: "updated_by"
  add_foreign_key "key_result_check_ins", "companies"
  add_foreign_key "key_result_check_ins", "company_memberships", column: "membership_id"
  add_foreign_key "key_result_check_ins", "key_results"
  add_foreign_key "key_results", "companies"
  add_foreign_key "key_results", "objectives"
  add_foreign_key "leave_balances", "employee_profiles"
  add_foreign_key "leave_balances", "leave_types"
  add_foreign_key "leave_balances", "users", column: "overridden_by"
  add_foreign_key "leave_requests", "employee_profiles"
  add_foreign_key "leave_requests", "leave_balances"
  add_foreign_key "leave_requests", "leave_types"
  add_foreign_key "leave_requests", "users", column: "manager_reviewed_by"
  add_foreign_key "leave_requests", "users", column: "reviewed_by"
  add_foreign_key "leave_types", "companies"
  add_foreign_key "notifications", "companies"
  add_foreign_key "notifications", "users"
  add_foreign_key "objectives", "companies"
  add_foreign_key "objectives", "company_memberships", column: "owner_membership_id"
  add_foreign_key "objectives", "objectives", column: "parent_objective_id", on_delete: :nullify
  add_foreign_key "objectives", "okr_periods"
  add_foreign_key "okr_periods", "companies"
  add_foreign_key "payroll_entries", "employee_profiles"
  add_foreign_key "payroll_entries", "payroll_runs"
  add_foreign_key "payroll_items", "payroll_entries"
  add_foreign_key "payroll_runs", "companies"
  add_foreign_key "payroll_runs", "users", column: "created_by"
  add_foreign_key "payroll_runs", "users", column: "finalised_by"
  add_foreign_key "performance_review_scores", "performance_reviews"
  add_foreign_key "performance_reviews", "companies"
  add_foreign_key "performance_reviews", "employee_profiles"
  add_foreign_key "performance_reviews", "review_cycles"
  add_foreign_key "performance_reviews", "users", column: "reviewer_id"
  add_foreign_key "performance_reviews", "users", column: "signed_off_by"
  add_foreign_key "probation_extensions", "companies"
  add_foreign_key "probation_extensions", "probations"
  add_foreign_key "probation_reminders", "companies"
  add_foreign_key "probation_reminders", "probation_reviews"
  add_foreign_key "probation_reminders", "probations"
  add_foreign_key "probation_reviews", "companies"
  add_foreign_key "probation_reviews", "employee_profiles"
  add_foreign_key "probation_reviews", "probations"
  add_foreign_key "probations", "companies"
  add_foreign_key "probations", "employee_profiles"
  add_foreign_key "review_cycles", "companies"
  add_foreign_key "review_cycles", "users", column: "created_by"
  add_foreign_key "rota_entries", "employee_profiles"
  add_foreign_key "rota_entries", "rotas"
  add_foreign_key "rotas", "teams"
  add_foreign_key "rotas", "users", column: "created_by"
  add_foreign_key "salary_advances", "company_memberships"
  add_foreign_key "salary_advances", "users", column: "reviewed_by"
  add_foreign_key "salary_histories", "employee_profiles"
  add_foreign_key "salary_histories", "users", column: "changed_by"
  add_foreign_key "savings_plans", "company_memberships"
  add_foreign_key "savings_plans", "users", column: "approved_by"
  add_foreign_key "self_assessment_scores", "self_assessments"
  add_foreign_key "self_assessments", "companies"
  add_foreign_key "self_assessments", "employee_profiles"
  add_foreign_key "self_assessments", "employee_profiles", column: "shout_out_employee_profile_id"
  add_foreign_key "self_assessments", "review_cycles"
  add_foreign_key "self_assessments", "users", column: "reopened_by"
  add_foreign_key "teams", "companies"
  add_foreign_key "transactions", "company_memberships"
  add_foreign_key "withdrawal_requests", "company_memberships"
  add_foreign_key "withdrawal_requests", "savings_plans"
  add_foreign_key "withdrawal_requests", "users", column: "reviewed_by"
end
