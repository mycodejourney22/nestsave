module Probations
  # The reviewer submits a probation review. Every HR admin and super admin
  # (except the reviewer) gets a short report in-app and by email.
  class SubmitService
    def self.call(review:, user:, today: Date.current)
      new(review, user, today).call
    end

    def initialize(review, user, today)
      @review = review
      @user   = user
      @today  = today
    end

    def call
      unless @review.editable?(@today)
        return Result.failure(@review.window_open?(@today) ? "This review can no longer be submitted" :
                                "This review can't be submitted before #{@review.window_opens_on.strftime('%-d %b %Y')}")
      end
      return Result.failure(@review.errors.full_messages.to_sentence) unless @review.valid?(:submit)

      ActiveRecord::Base.transaction do
        @review.assign_attributes(status: "submitted", submitted_at: Time.current, reviewer_id: @user.id,
                                  reopen_note: nil, hr_acknowledged_by: nil, hr_acknowledged_at: nil)
        @review.save!(context: :submit)
      end
      notify_hr
      Result.success(@review)
    rescue => e
      Result.failure(e.message)
    end

    private

    def notify_hr
      recipients = Notifier.hr_users_for(@review, except_user_ids: [@user.id])
      recipients.each do |user|
        NotificationService.create(user: user, company: @review.company,
                                   title: "Probation review: #{@review.full_name}, #{@review.label}",
                                   body:  in_app_report, link: Notifier.admin_review_link(@review),
                                   category: "probation", event: "probation_review_submitted")
        ProbationMailer.review_submitted(user, @review).deliver_later
      end
    end

    # Concerns stay in the app; the email carries the summary only.
    def in_app_report
      parts = ["#{@review.progress_label} · average #{@review.average_rating} / 5"]
      parts << @review.recommendation_label if @review.final? && @review.recommendation
      parts << "Concerns: #{@review.concerns.truncate(160)}" if @review.concerns.present?
      "#{parts.join(' · ')}. Submitted by #{@user.full_name}."
    end
  end
end
