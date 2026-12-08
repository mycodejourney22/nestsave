module Recruitment
  # Hired candidate → employee, through the existing invite flow
  # (Admin::CompanyMembershipsController). This service does not invite anyone:
  #   .prefill  → the values for the invite form
  #   .call     → after the invite was created: link the profile and copy the CV
  class ConvertToEmployeeService
    def self.prefill(application:)
      return Result.failure("Only hired candidates can be converted to employees.") unless application.stage_hired?
      return Result.failure("This candidate has already been converted.") if application.employee_profile_id

      opening = application.job_opening
      Result.success(
        full_name:       application.candidate.full_name,
        email:           application.candidate.email,
        job_title:       opening&.title,
        team_id:         application.team_id,
        department_id:   opening&.department_id,
        employment_type: opening&.employment_type.presence || "full_time"
      )
    end

    def self.call(application:, profile:, user:)
      return Result.failure("Only hired candidates can be converted to employees.") unless application.stage_hired?
      return Result.failure("This candidate has already been converted.") if application.employee_profile_id
      unless profile.company_membership&.company_id == application.company_id
        return Result.failure("The employee profile belongs to another company.")
      end

      cv_data = nil
      cv_missing = false
      if application.cv.attached?
        cv_data = application.cv.blob.download.to_s
        if cv_data.bytesize != application.cv.blob.byte_size
          cv_data = nil
          cv_missing = true
        end
      end

      ActiveRecord::Base.transaction do
        application.update!(employee_profile: profile)

        if cv_data
          # A new blob (not shared), so purging the candidate later can't remove the employee's copy.
          blob = application.cv.blob
          doc = profile.documents.build(title: "CV", category: "other", uploaded_by: user.id,
                                        notes: "Copied from the job application")
          doc.file.attach(io: StringIO.new(cv_data), filename: blob.filename.to_s,
                          content_type: blob.content_type)
          doc.save!
        end
      end
      return Result.failure("We couldn't fetch the CV from storage, so it wasn't copied. Please upload it to their profile.") if cv_missing
      Result.success(application)
    rescue ActiveRecord::RecordInvalid => e
      Result.failure(e.record.errors.full_messages.to_sentence)
    end
  end
end
