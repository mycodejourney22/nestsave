# Per-request state. Reset automatically between requests.
#   real_membership - the user's actual membership in the current company
#   membership      - the effective one (a read-only preview while a super
#                     admin uses "View as", otherwise the real one)
#   view_as_role    - the previewed role, or nil when not previewing
class Current < ActiveSupport::CurrentAttributes
  attribute :real_membership, :membership, :view_as_role
end
