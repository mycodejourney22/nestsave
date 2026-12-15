module OrgChartTestHelper
  def cm(key) = company_memberships(key)

  # Fixtures are created in the same instant, so set the dates tests rely on.
  def created(key, time) = cm(key).update_columns(created_at: time)

  def add_person(name, role: "employee", team: nil, manages: nil, company: companies(:studio_a), **attrs)
    user = User.create!(full_name: name, email: "#{name.parameterize}-#{SecureRandom.hex(3)}@example.test", password: "password123")
    m = CompanyMembership.create!({ user: user, company: company, role: role, status: "active", team: manages }.merge(attrs))
    m.create_employee_profile!(job_title: "Tester", employment_start_date: Date.new(2024, 1, 1), team: team,
                               employee_number: "EMP-X#{SecureRandom.hex(4)}")
    m
  end

  def line_for(membership)
    OrgChart::ManagerResolver.new(OrgChart::Directory.new(membership.company.reload)).line(membership.id)
  end

  def manager_id_of(membership) = line_for(membership).manager_id

  def set_line(membership, target)
    OrgChart::SetReportingLineService.call(membership: membership.reload, reports_to_id: target&.id)
  end

  def count_queries(&block)
    count = 0
    counter = ->(*, payload) { count += 1 unless payload[:name] == "SCHEMA" || payload[:sql].match?(/\A(BEGIN|COMMIT|SAVEPOINT|RELEASE|ROLLBACK)/) }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
    count
  end
end
