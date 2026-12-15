module OrgChart
  # One member's own place in the organogram, for the organogram page, their
  # dashboard and their profile. Takes only the membership's id, so a "View as"
  # preview (role and team changed in memory) still gets the real position.
  class MyLine
    attr_reader :chart

    def initialize(membership, company)
      @company = company
      @chart   = Builder.call(company)
      @id      = membership.id
    end

    def me      = chart.person(@id)
    def manager = me&.manager
    def owner?  = me.present? && me.equal?(chart.owner)

    # The only colleague's email a page shows. Looked up for this one person.
    def manager_email
      return unless manager
      @manager_email ||= User.joins(:company_memberships)
                             .where(company_memberships: { id: manager.id, company_id: @company.id })
                             .pick(:email)
    end
  end
end
