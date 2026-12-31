# The year picked on the Team leave pages: last year, this year or next year.
module LeaveYear
  extend ActiveSupport::Concern

  private

  def set_leave_year
    this_year = Date.current.year
    @years = [this_year - 1, this_year, this_year + 1]
    @year  = @years.include?(params[:year].to_i) ? params[:year].to_i : this_year
  end
end
