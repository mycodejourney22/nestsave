# Employees' deadline for their self-assessment. Comes before manager_due_on so
# managers can read the self-assessment before writing their review.
class AddSelfAssessmentDueOnToReviewCycles < ActiveRecord::Migration[7.1]
  def up
    add_column :review_cycles, :self_assessment_due_on, :date
    execute "UPDATE review_cycles SET self_assessment_due_on = manager_due_on - 7"
  end

  def down
    remove_column :review_cycles, :self_assessment_due_on
  end
end
