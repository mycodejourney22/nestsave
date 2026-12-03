class CreateRecruitment < ActiveRecord::Migration[7.1]
  def change
    change_table :companies, bulk: true do |t|
      t.boolean :careers_page_enabled, null: false, default: false
      t.text    :careers_intro
      t.integer :candidate_retention_months, null: false, default: 6
    end

    create_table :job_openings, id: :uuid do |t|
      t.references :company,     type: :uuid, null: false, foreign_key: true
      t.references :team,        type: :uuid, foreign_key: true
      t.references :department,  type: :uuid, foreign_key: true
      t.references :hiring_need, type: :uuid, foreign_key: true
      t.uuid    :hiring_manager_id

      # The role
      t.string  :title,           null: false
      t.string  :employment_type
      t.integer :positions_count, null: false, default: 1

      # Location and pay
      t.string  :location
      t.string  :work_arrangement, null: false, default: "on_site"
      t.decimal :salary_min, precision: 12, scale: 2
      t.decimal :salary_max, precision: 12, scale: 2
      t.string  :salary_period,   null: false, default: "year"
      t.boolean :salary_visible,  null: false, default: false

      # Job description (plain text)
      t.string :summary, limit: 280
      t.text   :description
      t.text   :responsibilities
      t.text   :requirements
      t.text   :nice_to_have
      t.text   :benefits

      # Applications
      t.date   :closes_on
      t.string :cover_letter_mode, null: false, default: "optional"

      # Status
      t.string   :slug,   null: false
      t.string   :status, null: false, default: "draft"
      t.datetime :opened_at
      t.datetime :closed_at

      t.uuid     :created_by
      t.uuid     :updated_by
      t.datetime :deleted_at
      t.timestamps
    end
    add_index :job_openings, [:company_id, :slug], unique: true, where: "deleted_at IS NULL",
              name: "index_job_openings_on_company_and_slug"
    add_index :job_openings, [:company_id, :status]
    add_index :job_openings, :deleted_at
    add_foreign_key :job_openings, :users, column: :hiring_manager_id
    add_foreign_key :job_openings, :users, column: :created_by
    add_foreign_key :job_openings, :users, column: :updated_by
    add_check_constraint :job_openings, "positions_count >= 1", name: "job_openings_positions_count_positive"

    create_table :candidates, id: :uuid do |t|
      t.references :company, type: :uuid, null: false, foreign_key: true
      t.string   :first_name, null: false
      t.string   :last_name,  null: false
      t.string   :email,      null: false
      t.string   :phone
      t.string   :location
      t.string   :linkedin_url
      t.datetime :consent_given_at
      t.date     :retain_until
      t.datetime :deleted_at
      t.timestamps
    end
    add_index :candidates, "company_id, lower(email)", unique: true, where: "deleted_at IS NULL",
              name: "index_candidates_on_company_and_lower_email"
    add_index :candidates, :retain_until
    add_index :candidates, :deleted_at

    create_table :job_applications, id: :uuid do |t|
      t.references :company,          type: :uuid, null: false, foreign_key: true
      t.references :candidate,        type: :uuid, null: false, foreign_key: true
      t.references :job_opening,      type: :uuid, foreign_key: true
      t.references :employee_profile, type: :uuid, foreign_key: true
      t.text     :cover_letter
      t.string   :source,        null: false, default: "careers_page"
      t.string   :source_detail
      t.string   :stage,         null: false, default: "new"
      t.datetime :stage_changed_at, null: false
      t.string   :rejection_reason
      t.text     :rejection_note
      t.integer  :rating
      t.uuid     :added_by
      t.datetime :deleted_at
      t.timestamps
    end
    add_index :job_applications, [:job_opening_id, :candidate_id], unique: true,
              where: "job_opening_id IS NOT NULL AND deleted_at IS NULL",
              name: "index_job_applications_on_opening_and_candidate"
    add_index :job_applications, [:company_id, :stage]
    add_index :job_applications, :deleted_at
    add_foreign_key :job_applications, :users, column: :added_by
    add_check_constraint :job_applications, "rating IS NULL OR rating BETWEEN 1 AND 5",
                         name: "job_applications_rating_range"

    create_table :application_stage_changes, id: :uuid do |t|
      t.references :job_application, type: :uuid, null: false, foreign_key: true
      t.string   :from_stage
      t.string   :to_stage, null: false
      t.uuid     :changed_by
      t.text     :note
      t.datetime :created_at, null: false
    end
    add_foreign_key :application_stage_changes, :users, column: :changed_by

    create_table :application_notes, id: :uuid do |t|
      t.references :job_application, type: :uuid, null: false, foreign_key: true
      t.uuid :author_id # nil for system notes (e.g. a repeat careers-page application)
      t.text :body,      null: false
      t.timestamps
    end
    add_foreign_key :application_notes, :users, column: :author_id

    create_table :interviews, id: :uuid do |t|
      t.references :job_application, type: :uuid, null: false, foreign_key: true
      t.datetime :scheduled_at, null: false
      t.string   :mode,         null: false, default: "video"
      t.string   :location_or_link
      t.uuid     :interviewer_id
      t.text     :feedback
      t.integer  :score
      t.string   :recommendation
      t.timestamps
    end
    add_index :interviews, :interviewer_id
    add_foreign_key :interviews, :users, column: :interviewer_id
    add_check_constraint :interviews, "score IS NULL OR score BETWEEN 1 AND 5", name: "interviews_score_range"
  end
end
