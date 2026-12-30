require "test_helper"

class EmployeeInvitesTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @company = companies(:studio_a)
    sign_in users(:hr_a)
  end

  def invite(overrides = {})
    post admin_company_memberships_path(@company.slug), params: {
      company_membership: {
        full_name: "Grace Hall", email: "grace@studio-a.test", job_title: "Editor",
        employment_type: "full_time", employment_start_date: Date.current.to_s,
        initial_salary: "2500", start_probation: "1"
      }.merge(overrides)
    }
  end

  # The November 2026 bot sign-ups each took one of the 9,000 old EMP-1000..9999 numbers.
  def use_up_four_digit_employee_numbers
    company_id = companies(:studio_b).id
    ids = CompanyMembership.insert_all!(Array.new(9000) { { company_id: company_id } }, returning: :id).rows.flatten
    EmployeeProfile.insert_all!(
      ids.each_with_index.map do |id, i|
        { company_membership_id: id, employee_number: "EMP-#{1000 + i}", employment_start_date: Date.current }
      end
    )
  end

  test "an invite is sent even when every four-digit employee number is taken" do
    use_up_four_digit_employee_numbers

    assert_difference("CompanyMembership.pending_invites.count", 1) do
      assert_enqueued_emails(2) { invite }
    end
    assert_redirected_to admin_company_memberships_path(@company.slug)
  end

  test "an invite that can't be saved shows the reason and sends nothing" do
    assert_no_difference(["CompanyMembership.count", "EmployeeProfile.count"]) do
      assert_no_enqueued_emails { invite(employment_start_date: "") }
    end
    assert_response :unprocessable_entity
    assert_match "Employment start date can&#39;t be blank", response.body
  end

  test "invites still work while sign-ups are being throttled" do
    Rack::Attack.reset!
    travel_to(Time.current.beginning_of_hour + 1.minute) do
      31.times { |i| post registration_path, params: { user: { email: "bot@example.com" } }, env: { "REMOTE_ADDR" => "192.0.2.#{i + 1}" } }
      assert_response :too_many_requests

      sign_in users(:hr_a)
      assert_enqueued_emails(2) { invite }
      assert_redirected_to admin_company_memberships_path(@company.slug)

      sign_out users(:hr_a)
      token = CompanyMembership.find_by!(invited_email: "grace@studio-a.test").invitation_token
      patch accept_invitation_path(token: token), params: { password: "password123", password_confirmation: "password123" }
      assert_redirected_to employee_dashboard_path(@company.slug)
    end
  ensure
    Rack::Attack.reset!
  end
end
