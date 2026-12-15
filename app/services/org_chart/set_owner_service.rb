module OrgChart
  # Chooses which super admin is at the top of the organogram. Blank goes back
  # to the default, the oldest one.
  class SetOwnerService
    def self.call(company:, membership_id:)
      company.with_lock do
        if company.update(owner_membership_id: membership_id.presence)
          # The owner reports to nobody, so drop any exception they had.
          owner = Owner.for(company)
          owner.update!(reports_to_id: nil) if owner&.reports_to_id
          Result.success(owner)
        else
          Result.failure(company.errors.full_messages.to_sentence)
        end
      end
    end
  end
end
