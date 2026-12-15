class AddOwnerMembershipToCompanies < ActiveRecord::Migration[7.1]
  def change
    add_reference :companies, :owner_membership, type: :uuid, null: true, index: true,
                  foreign_key: { to_table: :company_memberships, on_delete: :nullify }
  end
end
