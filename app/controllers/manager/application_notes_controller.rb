module Manager
  class ApplicationNotesController < ApplicationController
    include RecruitmentAccess

    before_action :require_team_manager!

    def create
      application = find_visible_application(params[:job_application_id])
      note = application.notes.build(author: current_user, body: params.dig(:application_note, :body).to_s.strip)
      authorize note
      if note.save
        redirect_to manager_job_application_path(@current_company.slug, application, anchor: "notes"), notice: "Note added."
      else
        redirect_to manager_job_application_path(@current_company.slug, application, anchor: "notes"),
                    alert: note.errors.full_messages.to_sentence
      end
    end
  end
end
