# Each member's own payment methods (PRD §12): owners and co-owners add them; only the one who added a
# method can see, edit, archive or delete it. Viewers have none
class PaymentMethodPolicy < ApplicationPolicy
  def index? = membership.present?
  def write? = membership&.can_write? || false
  alias_method :new?, :write?
  alias_method :create?, :write?
  alias_method :from_notes?, :write?
  alias_method :assign_from_notes?, :write?
  alias_method :looks_right?, :write?

  def own? = write? && record.is_a?(PaymentMethod) && record.user_id == membership.user_id
  alias_method :edit?, :own?
  alias_method :update?, :own?
  alias_method :archive?, :own?
  alias_method :destroy?, :own?
end
