module CheckIns
  # Shared by LogService and EditService: puts the form's values on a check-in.
  module SaveNotes
    private

    def assign_notes(check_in, params)
      params = params.to_h.with_indifferent_access
      (CheckIn::NOTES.keys + ["private_note"]).each do |field|
        next unless params.key?(field)
        # Browsers send CRLF: without this, saving unchanged text looks like an edit.
        check_in[field] = params[field].to_s.gsub("\r\n", "\n").strip.presence
      end
      check_in.held_on = params[:held_on] if params.key?(:held_on)
      check_in.format  = params[:format].presence_in(CheckIn::FORMATS.keys) if params.key?(:format)
      if params.key?(:key_result_ids)
        allowed = KeyResults.options_for(check_in).map(&:id)
        check_in.key_result_ids = allowed & Array(params[:key_result_ids])
      end
    end
  end
end
