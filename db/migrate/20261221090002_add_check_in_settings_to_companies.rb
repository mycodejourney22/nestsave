class AddCheckInSettingsToCompanies < ActiveRecord::Migration[7.1]
  def up
    add_column :companies, :check_in_reminder_day, :integer, null: false, default: 20
    add_column :companies, :check_ins_enabled, :boolean, null: false, default: true
    # The first month check-ins open for. New companies get the month after signup.
    add_column :companies, :check_ins_start_on, :date
    execute "UPDATE companies SET check_ins_start_on = '2027-01-01'"
  end

  def down
    remove_columns :companies, :check_in_reminder_day, :check_ins_enabled, :check_ins_start_on
  end
end
