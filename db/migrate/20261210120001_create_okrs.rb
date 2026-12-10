# Objectives & key results: super admin, HR admins and team managers only.
class CreateOkrs < ActiveRecord::Migration[7.1]
  def change
    create_table :okr_periods, id: :uuid do |t|
      t.references :company, null: false, foreign_key: true, type: :uuid
      t.string   :name,      null: false
      t.date     :starts_on, null: false
      t.date     :ends_on,   null: false
      t.string   :status,    null: false, default: "open" # "closed" once closed; upcoming/active come from the dates
      t.datetime :closed_at
      t.uuid     :created_by
      t.datetime :deleted_at
      t.timestamps
    end
    add_index :okr_periods, [:company_id, :name], unique: true, where: "deleted_at IS NULL"
    add_check_constraint :okr_periods, "ends_on > starts_on", name: "okr_periods_ends_after_start"

    create_table :objectives, id: :uuid do |t|
      t.references :company,    null: false, foreign_key: true, type: :uuid
      t.references :okr_period, null: false, foreign_key: true, type: :uuid
      t.string     :level,      null: false
      t.references :owner_membership, null: false, type: :uuid, foreign_key: { to_table: :company_memberships }
      t.references :parent_objective, null: true,  type: :uuid, foreign_key: { to_table: :objectives, on_delete: :nullify }
      t.string   :title,       null: false
      t.text     :description
      t.string   :status,      null: false, default: "draft"
      t.decimal  :progress,    precision: 5, scale: 2, null: false, default: 0
      t.integer  :position,    null: false, default: 0
      t.datetime :completed_at
      t.uuid     :created_by
      t.datetime :deleted_at
      t.timestamps
    end
    add_index :objectives, [:company_id, :okr_period_id, :level, :status]
    add_index :objectives, [:owner_membership_id, :okr_period_id]

    create_table :key_results, id: :uuid do |t|
      t.references :objective, null: false, foreign_key: true, type: :uuid
      t.references :company,   null: false, foreign_key: true, type: :uuid
      t.string  :title,         null: false
      t.string  :metric_type,   null: false, default: "number"
      t.decimal :start_value,   precision: 14, scale: 2
      t.decimal :target_value,  precision: 14, scale: 2
      t.decimal :current_value, precision: 14, scale: 2
      t.string  :unit
      t.boolean :completed,     null: false, default: false
      t.string  :confidence,    null: false, default: "on_track"
      t.decimal :progress,      precision: 5, scale: 2, null: false, default: 0
      t.integer :position,      null: false, default: 0
      t.datetime :deleted_at
      t.timestamps
    end

    # History: never edited or deleted.
    create_table :key_result_check_ins, id: :uuid do |t|
      t.references :key_result, null: false, foreign_key: true, type: :uuid
      t.references :company,    null: false, foreign_key: true, type: :uuid
      t.references :membership, null: false, type: :uuid, foreign_key: { to_table: :company_memberships }
      t.decimal :previous_value, precision: 14, scale: 2
      t.decimal :value,          precision: 14, scale: 2
      t.boolean :completed
      t.string  :confidence, null: false
      t.text    :note
      t.datetime :created_at, null: false
    end
    add_index :key_result_check_ins, [:key_result_id, :created_at]
  end
end
