# Shared by the admin and manager recruitment controllers: load applications
# only through the policy scope, and stream CVs without ever exposing a storage URL.
module RecruitmentAccess
  extend ActiveSupport::Concern

  private

  def visible_applications
    JobApplicationPolicy.visible_to(@current_membership)
  end

  def find_visible_application(id)
    visible_applications.includes(:candidate, :team, :job_opening).find(id)
  end

  # Only PDFs may be shown inline; everything else downloads.
  def stream_attachment(attachment, inline: false)
    raise ActiveRecord::RecordNotFound unless attachment.attached?

    disposition = inline && attachment.blob.content_type == "application/pdf" ? "inline" : "attachment"
    data = attachment.download.to_s
    # Storage answered with an error page or nothing: don't hand out a broken file.
    if data.bytesize != attachment.blob.byte_size
      Rails.logger.error("[recruitment] #{attachment.blob.key}: got #{data.bytesize} bytes from storage, " \
                         "expected #{attachment.blob.byte_size}")
      return head(:bad_gateway) if inline
      return redirect_back fallback_location: root_path,
                           alert: "We couldn't fetch this file from storage. Please try again in a moment."
    end

    response.headers["Cache-Control"]          = "private, no-store"
    response.headers["X-Content-Type-Options"] = "nosniff"
    send_data data,
              filename:    attachment.filename.to_s,
              type:        attachment.blob.content_type,
              disposition: disposition
  end

  def stream_cv(application)
    authorize application, :cv?
    stream_attachment(application.cv, inline: params[:disposition] == "inline")
  end

  def stream_cover_letter_file(application)
    authorize application, :cv?
    stream_attachment(application.cover_letter_file)
  end

  def uploaded_file(value)
    value.is_a?(ActionDispatch::Http::UploadedFile) ? value : nil
  end
end
