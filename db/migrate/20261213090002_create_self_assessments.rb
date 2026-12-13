# Year-end self-assessments. Personal answers only: the anonymous company
# feedback (section 4) lives in company_feedback_responses, with no link back.
class CreateSelfAssessments < ActiveRecord::Migration[7.1]
  def change
    create_table :self_assessments, id: :uuid do |t|
      t.references :review_cycle,     null: false, foreign_key: true, type: :uuid
      t.references :company,          null: false, foreign_key: true, type: :uuid
      t.references :employee_profile, null: false, foreign_key: true, type: :uuid
      t.string   :status, null: false, default: "not_started"
      t.datetime :submitted_at
      t.datetime :reopened_at
      t.uuid     :reopened_by
      t.text     :reopen_note
      # Records only THAT section 4 was sent, never what was answered.
      t.boolean  :company_feedback_submitted, null: false, default: false

      # 1. Looking back
      t.text :standout_moment
      t.text :proudest_work
      t.text :learned
      t.text :biggest_challenge
      t.text :frustrations
      t.text :do_differently
      t.text   :previous_goals_review
      t.string :previous_goals_outcome

      # 2. Role and wellbeing
      t.string  :workload
      t.integer :role_clarity
      t.integer :feels_recognised
      t.integer :work_life_balance
      t.text    :outside_work_note

      # 3. Manager and team (HR only)
      t.integer :manager_support
      t.string  :feedback_frequency
      t.text    :manager_one_thing
      t.uuid    :shout_out_employee_profile_id
      t.text    :shout_out_reason

      # 5. Next year
      t.text   :goals
      t.text   :skills_to_develop
      t.text   :career_direction
      t.string :interested_in_more_responsibility
      t.text   :support_needed
      t.text   :discuss_in_one_to_one

      t.decimal  :overall_self_score, precision: 3, scale: 2
      t.datetime :deleted_at
      t.timestamps
    end
    add_index :self_assessments, [:review_cycle_id, :employee_profile_id], unique: true,
              name: "index_self_assessments_on_cycle_and_profile"
    add_index :self_assessments, [:company_id, :status]
    add_foreign_key :self_assessments, :users, column: :reopened_by
    add_foreign_key :self_assessments, :employee_profiles, column: :shout_out_employee_profile_id

    create_table :self_assessment_scores, id: :uuid do |t|
      t.references :self_assessment, null: false, foreign_key: true, type: :uuid
      t.string  :criterion, null: false
      t.integer :score,     null: false
      t.text    :comment
      t.timestamps
    end
    add_index :self_assessment_scores, [:self_assessment_id, :criterion], unique: true,
              name: "index_self_assessment_scores_on_assessment_and_criterion"
  end
end
