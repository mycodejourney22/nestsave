# Anonymous company feedback (self-assessment section 4).
#
# Deliberately has NO user, membership or employee profile column, and no
# timestamps at all: a submission time could be matched against
# self_assessments.submitted_at to work out who wrote what. The cycle is
# enough for grouping. team_id is only used for grouped results, which are
# hidden below CompanyFeedbackResponse::MIN_GROUP_SIZE responses.
class CreateCompanyFeedbackResponses < ActiveRecord::Migration[7.1]
  def change
    create_table :company_feedback_responses, id: :uuid do |t|
      t.references :review_cycle, null: false, foreign_key: true, type: :uuid
      t.references :company,      null: false, foreign_key: true, type: :uuid
      t.references :team,         null: true,  foreign_key: true, type: :uuid
      t.integer :recommend_score
      t.text    :recommend_reason
      t.text    :likes_most
      t.text    :likes_least
      t.string  :has_tools
      t.text    :tools_missing
      t.text    :management_suggestions
      t.integer :feels_informed
      t.string  :sees_self_here_next_year
    end
  end
end
