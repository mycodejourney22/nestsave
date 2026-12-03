class CreatePerformanceReviews < ActiveRecord::Migration[7.1]
  def change
    create_table :review_cycles, id: :uuid do |t|
      t.references :company, type: :uuid, null: false, foreign_key: true
      t.string  :name,           null: false
      t.date    :period_start,   null: false
      t.date    :period_end,     null: false
      t.date    :manager_due_on, null: false
      t.string  :status,         null: false, default: "draft"
      t.uuid    :created_by
      t.datetime :deleted_at
      t.timestamps
    end
    add_index :review_cycles, [:company_id, :name], unique: true,
              where: "deleted_at IS NULL", name: "index_review_cycles_on_company_and_name"
    add_index :review_cycles, :deleted_at
    add_foreign_key :review_cycles, :users, column: :created_by

    create_table :performance_reviews, id: :uuid do |t|
      t.references :review_cycle,     type: :uuid, null: false, foreign_key: true
      t.references :company,          type: :uuid, null: false, foreign_key: true
      t.references :employee_profile, type: :uuid, null: false, foreign_key: true
      t.uuid     :reviewer_id
      t.uuid     :signed_off_by
      t.datetime :signed_off_at
      t.datetime :submitted_at
      t.string   :status, null: false, default: "not_started"
      t.decimal  :overall_score, precision: 3, scale: 2
      t.text     :strengths
      t.text     :weaknesses
      t.string   :recommendation
      t.text     :training_needed
      t.text     :justification
      t.text     :follow_up
      t.text     :reopen_note
      t.datetime :deleted_at
      t.timestamps
    end
    add_index :performance_reviews, [:review_cycle_id, :employee_profile_id], unique: true,
              name: "index_performance_reviews_on_cycle_and_profile"
    add_index :performance_reviews, [:company_id, :status]
    add_index :performance_reviews, :deleted_at
    add_foreign_key :performance_reviews, :users, column: :reviewer_id
    add_foreign_key :performance_reviews, :users, column: :signed_off_by

    create_table :performance_review_scores, id: :uuid do |t|
      t.references :performance_review, type: :uuid, null: false, foreign_key: true, index: false
      t.string  :criterion, null: false
      t.integer :score,     null: false
      t.timestamps
    end
    add_index :performance_review_scores, [:performance_review_id, :criterion], unique: true,
              name: "index_performance_review_scores_on_review_and_criterion"
    add_check_constraint :performance_review_scores, "score BETWEEN 1 AND 5",
                         name: "performance_review_scores_score_range"

    create_table :hiring_needs, id: :uuid do |t|
      t.references :review_cycle, type: :uuid, null: false, foreign_key: true
      t.references :company,      type: :uuid, null: false, foreign_key: true
      t.references :team,         type: :uuid, foreign_key: true
      t.string :role_title, null: false
      t.string :reason,     null: false
      t.text   :notes
      t.uuid   :created_by
      t.timestamps
    end
    add_foreign_key :hiring_needs, :users, column: :created_by
  end
end
