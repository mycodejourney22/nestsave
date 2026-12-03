module Recruitment
  # Find-or-build a candidate by email within a company. Existing records keep
  # their details; only blank fields are filled in, so a public form can't
  # overwrite someone else's record by knowing their email address.
  module CandidateFinder
    module_function

    FIELDS = %i[first_name last_name phone location linkedin_url].freeze

    def find_or_build(company, attrs)
      email = attrs[:email].to_s.strip.downcase
      candidate = Candidate.find_by_email(company, email) || company.candidates.build(email: email)
      FIELDS.each do |f|
        value = attrs[f].to_s.strip
        candidate[f] = value if value.present? && candidate[f].blank?
      end
      candidate
    end

    def extend_retention(candidate, company, from: Date.current)
      retain = from + company.candidate_retention_months.months
      candidate.retain_until = [candidate.retain_until, retain].compact.max
    end
  end
end
