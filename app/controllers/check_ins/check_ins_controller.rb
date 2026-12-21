module CheckIns
  class CheckInsController < BaseController
    before_action :set_check_in

    def show
      authorize @check_in
      @key_results = policy(@check_in).notes? ? KeyResults.linked_to(@check_in, @current_membership) : []
    end

    def edit
      authorize @check_in
      load_form
    end

    def log
      authorize @check_in
      save LogService, "Check-in logged. #{@check_in.report_name} has been asked to confirm it."
    end

    def update
      authorize @check_in
      save EditService, "Check-in saved."
    end

    def confirm
      authorize @check_in
      finish ConfirmService.call(check_in: @check_in, user: current_user), "Check-in confirmed."
    end

    def dispute
      authorize @check_in
      finish DisputeService.call(check_in: @check_in, user: current_user, note: params[:dispute_note]),
             "Thanks. Your manager and the owner have been told."
    end

    def cancel
      authorize @check_in
      finish CancelService.call(check_in: @check_in, user: current_user, reason: params[:cancelled_reason]), "Check-in cancelled."
    end

    private

    # HR can open anyone's, but the page then shows the status only.
    def set_check_in
      @check_in = with_people(CheckInPolicy.status_visible_to(@current_membership)).find(params[:id])
    end

    def check_in_params
      params.require(:check_in).permit(:held_on, :format, *CheckIn::NOTES.keys, :private_note, key_result_ids: [])
    end

    def save(service, notice)
      result = service.call(check_in: @check_in, user: current_user, params: check_in_params)
      return redirect_to(check_ins_check_in_path(@current_company.slug, @check_in), notice: notice) if result.success?

      flash.now[:alert] = result.error
      load_form
      render :edit, status: :unprocessable_entity
    end

    def finish(result, notice)
      flash_type = result.success? ? { notice: notice } : { alert: result.error }
      redirect_to check_ins_check_in_path(@current_company.slug, @check_in), **flash_type
    end

    def load_form
      @key_result_options = KeyResults.options_for(@check_in)
      @previous = CheckInPolicy.managed_by(@current_membership)
                               .where(report_membership_id: @check_in.report_membership_id, status: %w[logged confirmed])
                               .where(month: ...@check_in.month).order(month: :desc).first
    end
  end
end
