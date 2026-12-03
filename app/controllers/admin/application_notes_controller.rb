module Admin
  class ApplicationNotesController < ApplicationController
    include RecruitmentAccess

    before_action :require_hr!
    before_action :set_application

    def create
      note = @application.notes.build(author: current_user, body: params.dig(:application_note, :body).to_s.strip)
      authorize note
      if note.save
        redirect_to admin_job_application_path(@current_company.slug, @application, anchor: "notes"), notice: "Note added."
      else
        redirect_to admin_job_application_path(@current_company.slug, @application, anchor: "notes"),
                    alert: note.errors.full_messages.to_sentence
      end
    end

    def destroy
      note = @application.notes.find(params[:id])
      authorize note
      note.destroy!
      redirect_to admin_job_application_path(@current_company.slug, @application, anchor: "notes"), notice: "Note deleted."
    end

    private

    def set_application
      @application = find_visible_application(params[:job_application_id])
    end
  end
end
