require "csv"

module CheckIns
  # Everyone's completion. Super admins and HR; HR sees statuses only, so
  # nothing here shows notes.
  class TrackerController < BaseController
    MONTHS = 6

    before_action -> { authorize @current_company, :tracker?, policy_class: CheckInPolicy }

    def index
      this_month = Date.current.beginning_of_month
      @months    = (0...MONTHS).map { |n| this_month << n }.reverse
      @stats     = Stats.new(@current_company, months: @months)
      load_managers

      respond_to do |format|
        format.html do
          @this_month   = @stats.month(this_month)
          @last_month   = @stats.month(this_month.prev_month)
          @missed_count = (1..3).sum { |n| @stats.month(this_month << n).missed }
          load_attention
        end
        format.csv { send_data grid_csv, filename: "check-ins-#{Date.current}.csv", type: "text/csv" }
      end
    end

    def show
      @manager   = CompanyMembership.where(company_id: @current_company.id).find(params[:membership_id])
      @by_month  = with_people(status_scope.where(manager_membership_id: @manager.id))
                     .order(month: :desc).to_a.group_by(&:month)
    end

    private

    def status_scope = CheckInPolicy.status_visible_to(@current_membership)

    # Owner first, then by name. Includes people who have since left.
    def load_managers
      owner_id  = OrgChart::Owner.for(@current_company)&.id
      @managers = CompanyMembership.where(company_id: @current_company.id, id: @stats.manager_ids).includes(:user)
                                   .sort_by { |m| [m.id == owner_id ? 0 : 1, m.display_name.downcase] }
    end

    def load_attention
      recent = with_people(status_scope).order(month: :desc)
      @disputed    = recent.disputed.to_a
      @missed      = recent.missed.where(month: (Date.current.beginning_of_month << 3)..).to_a
      @unconfirmed = recent.logged.where(disputed_at: nil, logged_at: ...CheckIn::CONFIRM_AFTER_DAYS.days.ago).to_a
    end

    def grid_csv
      CSV.generate(headers: true) do |csv|
        csv << ["Manager", *@months.map { |m| m.strftime("%b %Y") }]
        @managers.each do |manager|
          # "4 of 5", not "4/5": spreadsheets turn that into a date.
          cells = @months.map { |m| @stats.cell(manager.id, m) }
          csv << [safe_cell(manager.display_name), *cells.map { |c| c.total.zero? ? "" : "#{c.done} of #{c.total}" }]
        end
      end
    end

    # A name starting with = + - or @ would run as a formula in a spreadsheet.
    def safe_cell(text) = text.match?(/\A[=+\-@]/) ? "'#{text}" : text
  end
end
