# Spending is each person's own: every member, viewers too, logs theirs and sees only theirs. A row
# can be changed or deleted only by the person who added it (others never find it: the controller looks
# rows up among Current.user's own)
class SpendingPolicy < ApplicationPolicy
  def index? = membership.present?
  alias_method :new?, :index?
  alias_method :create?, :index?

  def own? = membership.present? && record.is_a?(Spending) && record.user_id == membership.user_id
  alias_method :edit?, :own?
  alias_method :update?, :own?
  alias_method :destroy?, :own?
end
