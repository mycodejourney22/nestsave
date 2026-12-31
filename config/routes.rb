Rails.application.routes.draw do
  get "/health", to: proc { [200, {}, ["OK"]] }
  devise_for :users, controllers: {
    sessions:      "users/sessions",
    registrations: "users/registrations"
  }

  scope "/:company_slug" do
    # Super admin "View as" role preview (session only)
    resource :view_as, only: [:create, :destroy], controller: "view_as"

    # Public careers pages: no login. Fixed paths must come before :opening_slug.
    get  "careers",                     to: "careers#index",               as: :careers
    get  "careers/apply",               to: "careers/applications#new",    as: :new_general_application
    post "careers/apply",               to: "careers/applications#create", as: :general_applications
    get  "careers/thanks",              to: "careers#thanks",              as: :careers_thanks
    get  "careers/privacy",             to: "careers#privacy",             as: :careers_privacy
    get  "careers/:opening_slug",       to: "careers#show",                as: :career
    get  "careers/:opening_slug/apply", to: "careers/applications#new",    as: :new_career_application
    post "careers/:opening_slug/apply", to: "careers/applications#create", as: :career_applications

    namespace :employee do
      get  "dashboard", to: "dashboard#show", as: :dashboard

      resources :savings_plans, only: [:index, :show, :new, :create] do
        resources :withdrawal_requests, only: [:new, :create], shallow: true
      end

      resources :salary_advances, only: [:index, :show, :new, :create]
      resources :transactions,    only: [:index]
      resources :notifications,   only: [:index] do
        member { patch :mark_read }
      end

      get "profile",   to: "profiles#show",   as: :profile
      get "documents", to: "documents#index", as: :documents

      resources :leave_requests, only: [:index, :new, :create, :destroy]
      resources :rotas,          only: [:index, :show]
      resources :payslips,       only: [:index, :show]

      # The employee's OWN self-assessment only. Never add performance reviews here.
      resources :self_assessments, only: [:index, :edit, :update, :show] do
        member { patch :submit }
      end
    end

    namespace :admin do
      get "dashboard", to: "dashboard#show", as: :dashboard

      resources :savings_plans, only: [:index] do
        member do
          get   :approve_form
          get   :decline_form
          get   :cancel_form
          patch :approve
          patch :decline
          patch :cancel
        end
      end

      resources :withdrawal_requests, only: [] do
        member do
          get  :approve_form
          get  :decline_form
          patch :approve
          patch :decline
        end
      end

      resources :salary_advances, only: [:index, :show, :edit, :update] do
        member do
          get  :approve_form
          get  :decline_form
          get  :disburse_form
          patch :approve
          patch :decline
          patch :disburse
        end
      end

      resources :company_memberships, only: [:index, :new, :create, :edit, :update, :destroy]
      resources :departments,         only: [:index, :new, :create, :edit, :update, :destroy]
      resources :teams,               only: [:index, :show, :new, :create, :edit, :update, :destroy]
      resources :leave_types,         only: [:index, :new, :create, :edit, :update]

      resources :payroll_runs, only: [:index, :new, :create, :show, :destroy] do
        member do
          patch :finalise
          patch :reopen
          patch :send_payslips
          get   :export_csv
          get   :export_bank_transfer
        end
        resources :payroll_entries, only: [:edit, :update] do
          member do
            delete :destroy_item
          end
        end
      end

      resources :leave_requests, only: [:index] do
        member do
          get   :approve_form
          get   :decline_form
          patch :approve
          patch :decline
        end
      end

      resource  :team_leave, only: [:show], controller: "team_leave"

      resources :leave_balances, only: [:create] do
        member { patch :override }
      end

      resources :rotas, only: [:index, :new, :create, :show] do
        member { patch :publish }
        resources :rota_entries, only: [:create, :update, :destroy]
      end

      # Performance reviews: confidential, HR only. Never add these to the employee namespace.
      resources :review_cycles, only: [:index, :show, :new, :create] do
        member do
          patch :open
          patch :close
          patch :open_self_assessments
          get   :export
          # Anonymous company feedback: totals only.
          get   :company_feedback
        end
        resources :hiring_needs, only: [:create, :destroy]
      end

      resources :performance_reviews, only: [:show, :edit, :update] do
        member do
          patch :submit
          patch :sign_off
          patch :reopen
          patch :update_follow_up
          patch :remind
        end
      end

      # Self-assessments: every section, section 3 included. HR only.
      resources :self_assessments, only: [:show] do
        member { patch :reopen }
      end

      # Probation: HR only. Never add these to the employee namespace.
      resources :probations, only: [:index, :show, :new, :create] do
        member do
          patch :extend_probation
          patch :decide
          patch :cancel
        end
      end
      # edit/update/submit when HR is the reviewer
      resources :probation_reviews, only: [:show, :edit, :update] do
        member do
          patch :submit
          patch :acknowledge
          patch :reopen
          patch :remind
        end
      end

      # Recruitment: HR only. Never add these to the employee namespace.
      # Must come before `resources :job_openings`, or "general" is read as an :id.
      get   "job_openings/general", to: "job_openings#general", as: :general_job_applications
      patch "careers_settings",     to: "careers_settings#update", as: :careers_settings
      resources :job_openings do
        member do
          patch :publish
          patch :close
          patch :reopen
          post  :duplicate
          get   :preview
        end
      end
      resources :candidates, only: [:index, :show, :new, :create, :edit, :update, :destroy] do
        collection { get :check_email }
      end
      resources :job_applications, only: [:index, :show, :update] do
        member do
          patch :move_stage
          patch :rate
          get   :cv
          get   :cover_letter_file
          get   :convert_to_employee
        end
        resources :application_notes, only: [:create, :destroy]
        resources :interviews,        only: [:create, :update, :destroy]
      end

      # Organogram exceptions: HR only.
      resources :reporting_lines, only: [:index, :update] do
        collection { patch :set_owner } # super admin only
      end

      resources :employee_profiles, only: [:index, :show, :edit, :update] do
        collection do
          get  :new_former
          post :create_former
        end
        member do
          patch :deactivate
          patch :reactivate
        end
        resources :employment_histories, only: [:new, :create, :edit, :update, :destroy]
        resources :salary_histories,     only: [:index, :new, :create]
        resources :bank_details,         only: [:show, :new, :create]
        resources :documents,            only: [:index, :new, :create, :destroy]
        resources :emergency_contacts,   only: [:index, :new, :create, :edit, :update, :destroy]
        resources :employee_references,  only: [:index, :new, :create, :edit, :update]
      end
    end

    # Organogram: visible to every member. Only the fields in OrgChart::Person.
    namespace :organisation do
      root to: "chart#show"
    end

    # OKRs: super admin, HR and managers only. Never add these to the employee namespace.
    namespace :okrs do
      root to: "objectives#index"
      resources :periods, only: [:index, :new, :create, :edit, :update] do # super admin only
        member { patch :close }
      end
      resources :objectives do
        member do
          patch :activate
          patch :complete
          patch :cancel
        end
        resources :key_results, only: [] do
          resources :check_ins, only: [:create]
        end
      end
      get "people",                to: "people#index", as: :people # super admin only
      get "people/:membership_id", to: "people#show",  as: :person
    end

    # Monthly check-ins: everyone can reach their own. Who can read what is in
    # CheckInPolicy. (OKR progress check-ins above are a different thing.)
    namespace :check_ins do
      root to: "mine#index"                      # as a report: my check-ins
      resources :team, only: [:index]            # as a manager: my direct reports this month
      # Fixed paths must come before `resources :check_ins`, or "tracker" is read as an :id.
      get   "tracker",                to: "tracker#index",   as: :tracker # super admin and HR (HR: status only)
      get   "tracker/:membership_id", to: "tracker#show",    as: :tracker_person
      patch "settings",               to: "settings#update", as: :settings # super admin only
      post  "request",                to: "requests#create", as: :request
      resources :check_ins, only: [:show, :edit, :update], path: "" do
        member do
          patch :log
          patch :confirm
          patch :dispute
          patch :cancel
        end
      end
    end

    namespace :manager do
      resources :job_applications, only: [:index, :show] do
        member do
          get :cv
          get :cover_letter_file
        end
        resources :application_notes, only: [:create]
        resources :interviews,        only: [:update]
      end

      resources :performance_reviews, only: [:index, :edit, :update] do
        member { patch :submit }
      end

      # Self-assessments: own team's submitted ones, sections 1, 2 and 5 only.
      resources :self_assessments, only: [:index, :show]

      # Probation reviews: own team only. Never add these to the employee namespace.
      resources :probation_reviews, only: [:index, :edit, :update] do
        member { patch :submit }
      end

      resource  :team_leave, only: [:show], controller: "team_leave"

      resources :leave_requests, only: [:index] do
        member do
          patch :approve
          patch :decline
        end
      end
    end
  end

  get   "/invitations/:token/accept", to: "invitations#show",   as: :accept_invitation
  patch "/invitations/:token/accept", to: "invitations#update"

  get  "/register", to: "registrations#new",    as: :new_registration
  post "/register", to: "registrations#create", as: :registration

  root to: "pages#home"
end
