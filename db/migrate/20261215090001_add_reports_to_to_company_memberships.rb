class AddReportsToToCompanyMemberships < ActiveRecord::Migration[7.1]
  def change
    add_reference :company_memberships, :reports_to, type: :uuid, null: true, index: true,
                  foreign_key: { to_table: :company_memberships, on_delete: :nullify }
  end
end
