# Repairs balances saved by three bugs, then leaves the new code to it:
#
#   1. HR's corrections were stored as 2 x new - old. The number HR typed is
#      still there as accrued_days - used_days, so that is what is restored.
#   2. Monthly earning was frozen when the balance was created. It is now
#      worked out when read, so nothing needs changing here.
#   3. Leave was charged to the year it was requested in. Days are moved to the
#      year they fall in, including requests over New Year.
class FixLeaveBalances < ActiveRecord::Migration[7.1]
  class Type < ActiveRecord::Base
    self.table_name = "leave_types"
    self.inheritance_column = nil
  end

  class Profile < ActiveRecord::Base
    self.table_name = "employee_profiles"
  end

  class Balance < ActiveRecord::Base
    self.table_name = "leave_balances"
    belongs_to :leave_type, class_name: "FixLeaveBalances::Type"
    belongs_to :employee_profile, class_name: "FixLeaveBalances::Profile"

    def earned
      return total_days unless leave_type.accrues_monthly
      on     = Date.current.clamp(Date.new(year, 1, 1), Date.new(year, 12, 31))
      start  = employee_profile.employment_start_date
      months = (on.year * 12 + on.month) - (start.year * 12 + start.month)
      (months.clamp(0, on.month) * total_days / 12).round(1)
    end
  end

  class Request < ActiveRecord::Base
    self.table_name = "leave_requests"

    def days_by_year
      (start_date.year..end_date.year).to_h do |year|
        from = [start_date, Date.new(year, 1, 1)].max
        to   = [end_date, Date.new(year, 12, 31)].min
        [year, (to - from).to_i + 1]
      end
    end
  end

  def up
    Balance.where.not(overridden_at: nil).find_each do |balance|
      granted = balance.accrued_days
      earned  = balance.earned
      balance.update_columns(accrued_days: earned, override_days: granted - earned)
    end

    Request.where(status: %w[pending manager_approved approved]).where.not(leave_balance_id: nil).find_each do |request|
      charged = Balance.find(request.leave_balance_id)
      days    = request.days_by_year
      next if days.keys == [charged.year]

      if request.status == "approved"
        moved   = request.total_days - days.fetch(charged.year, 0)
        changes = { used_days: charged.used_days - moved }
        # HR typed what was left after this leave came off: keep their number.
        if charged.overridden_at && request.reviewed_at && charged.overridden_at > request.reviewed_at
          changes[:override_days] = charged.override_days - moved
        end
        charged.update_columns(changes)
        days.except(charged.year).each do |year, count|
          balance = balance_for(charged, year)
          balance.update_columns(used_days: balance.used_days + count)
        end
      end

      request.update_columns(leave_balance_id: balance_for(charged, request.start_date.year).id)
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end

  private

  def balance_for(charged, year)
    Balance.find_or_create_by!(employee_profile_id: charged.employee_profile_id,
                               leave_type_id: charged.leave_type_id, year: year) do |b|
      b.total_days   = b.leave_type.default_days
      b.accrued_days = b.earned
    end
  end
end
