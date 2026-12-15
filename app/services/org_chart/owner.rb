module OrgChart
  # The person at the top of the organogram: the super admin chosen in
  # companies.owner_membership_id if they're still an active super admin,
  # otherwise the company's oldest active super admin. Nil if there isn't one.
  module Owner
    module_function

    def for(company)
      pick(CompanyMembership.active.super_admin.where(company_id: company.id), company.owner_membership_id)
    end

    # people: memberships or Directory rows, already limited to active ones.
    def pick(people, chosen_id)
      super_admins = people.select { |p| p.role == "super_admin" }
      super_admins.find { |p| p.id == chosen_id } || super_admins.min_by { |p| [p.created_at, p.id] }
    end
  end
end
