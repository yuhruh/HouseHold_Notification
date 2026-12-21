class Current < ActiveSupport::CurrentAttributes
  attribute :session, :household, :membership
  # Supplies::Units: a household's own units, looked up once per request or job
  attribute :supply_units
  delegate :user, to: :session, allow_nil: true
end
