class CreateCheckIns < ActiveRecord::Migration[7.1]
  def change
    create_table :check_ins, id: :uuid do |t|
      t.references :company, type: :uuid, null: false, foreign_key: true, index: false
      t.references :manager_membership, type: :uuid, null: false, foreign_key: { to_table: :company_memberships }, index: false
      t.references :report_membership,  type: :uuid, null: false, foreign_key: { to_table: :company_memberships }, index: false
      t.date    :month, null: false # always the 1st
      t.string  :status, null: false, default: "due"
      t.date    :held_on
      t.string  :format
      t.text    :going_well
      t.text    :blockers
      t.text    :feedback_given
      t.text    :recognition_given
      t.text    :agreed_actions
      t.text    :private_note # the manager and super admins only
      t.uuid    :key_result_ids, array: true, null: false, default: []
      t.datetime :logged_at
      t.uuid     :logged_by
      t.datetime :confirmed_at
      t.datetime :disputed_at
      t.text     :dispute_note
      t.datetime :missed_at
      t.text     :cancelled_reason
      t.timestamps
      t.datetime :deleted_at
    end
    add_foreign_key :check_ins, :users, column: :logged_by
    add_index :check_ins, [:report_membership_id, :month], unique: true, where: "deleted_at IS NULL",
              name: "index_check_ins_one_per_report_per_month"
    add_index :check_ins, [:manager_membership_id, :month]
    add_index :check_ins, [:company_id, :month, :status]

    # One row per automatic reminder sent. check_in_id is null only for the
    # owner's monthly report, which is about the whole company.
    create_table :check_in_reminders, id: :uuid do |t|
      t.references :company,  type: :uuid, null: false, foreign_key: true
      t.references :check_in, type: :uuid, null: true, foreign_key: true, index: false
      t.string   :kind, null: false
      t.date     :sent_on, null: false
      t.datetime :created_at, null: false
    end
    add_index :check_in_reminders, [:check_in_id, :kind, :sent_on], unique: true,
              where: "check_in_id IS NOT NULL", name: "index_check_in_reminders_once_a_day"
    add_index :check_in_reminders, [:company_id, :kind, :sent_on], unique: true,
              where: "check_in_id IS NULL", name: "index_check_in_reminders_company_once_a_day"
  end
end
