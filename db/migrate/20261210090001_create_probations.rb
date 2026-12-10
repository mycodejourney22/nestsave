# Probation tracking: confidential, HR and team managers only.
class CreateProbations < ActiveRecord::Migration[7.1]
  def change
    create_table :probations, id: :uuid do |t|
      t.references :company,          null: false, foreign_key: true, type: :uuid
      t.references :employee_profile, null: false, foreign_key: true, type: :uuid
      t.date     :starts_on,        null: false
      t.date     :original_ends_on, null: false
      t.date     :ends_on,          null: false
      t.string   :status,           null: false, default: "in_progress"
      t.uuid     :decided_by
      t.datetime :decided_at
      t.text     :decision_note
      t.boolean  :confirmed_without_final_review, null: false, default: false
      t.uuid     :created_by
      t.datetime :deleted_at
      t.timestamps
    end
    add_index :probations, [:company_id, :status]
    # One open probation per employee.
    add_index :probations, :employee_profile_id, unique: true,
              where: "status IN ('in_progress', 'extended') AND deleted_at IS NULL",
              name: "index_probations_one_open_per_employee"

    # History: never edited or deleted.
    create_table :probation_extensions, id: :uuid do |t|
      t.references :probation, null: false, foreign_key: true, type: :uuid
      t.references :company,   null: false, foreign_key: true, type: :uuid
      t.integer  :months,           null: false
      t.date     :previous_ends_on, null: false
      t.date     :new_ends_on,      null: false
      t.text     :reason,           null: false
      t.uuid     :extended_by
      t.datetime :created_at,       null: false
    end

    create_table :probation_reviews, id: :uuid do |t|
      t.references :probation,        null: false, foreign_key: true, type: :uuid
      t.references :company,          null: false, foreign_key: true, type: :uuid
      t.references :employee_profile, null: false, foreign_key: true, type: :uuid
      t.integer  :month_number, null: false
      t.boolean  :final,        null: false, default: false
      t.date     :due_on,       null: false
      t.string   :status,       null: false, default: "upcoming"
      t.uuid     :reviewer_id
      t.datetime :submitted_at
      t.uuid     :hr_acknowledged_by
      t.datetime :hr_acknowledged_at

      t.integer :rating_quality
      t.integer :rating_reliability
      t.integer :rating_attitude
      t.integer :rating_learning
      t.integer :rating_conduct

      t.string  :progress
      t.text    :going_well
      t.text    :concerns
      t.text    :support_actions
      t.string  :recommendation
      t.integer :recommended_extension_months
      t.text    :justification
      t.text    :reopen_note

      t.datetime :deleted_at
      t.timestamps
    end
    add_index :probation_reviews, [:probation_id, :month_number], unique: true
    add_index :probation_reviews, [:company_id, :status, :due_on]

    # Log of automatic reminders, so the daily job never sends the same one twice.
    create_table :probation_reminders, id: :uuid do |t|
      t.references :company,          null: false, foreign_key: true, type: :uuid
      t.references :probation,        null: false, foreign_key: true, type: :uuid
      t.references :probation_review, null: true,  foreign_key: true, type: :uuid
      t.string :kind,    null: false
      t.date   :sent_on, null: false
      t.datetime :created_at, null: false
    end
    add_index :probation_reminders, [:probation_id, :probation_review_id, :kind, :sent_on],
              unique: true, nulls_not_distinct: true, name: "index_probation_reminders_once_a_day"
  end
end
