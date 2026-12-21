module CheckIns
  # Reminder day and on/off, shown as a card on the tracker (the app has no
  # company settings page yet).
  class SettingsController < BaseController
    def update
      authorize @current_company, :settings?, policy_class: CheckInPolicy
      if @current_company.update(params.require(:company).permit(:check_in_reminder_day, :check_ins_enabled))
        redirect_to check_ins_tracker_path(@current_company.slug), notice: "Check-in settings saved."
      else
        redirect_to check_ins_tracker_path(@current_company.slug), alert: @current_company.errors.full_messages.to_sentence
      end
    end
  end
end
