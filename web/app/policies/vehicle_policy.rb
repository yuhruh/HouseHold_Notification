# Everyone in the household sees its vehicles and fill-ups; owners and co-owners add and change them
class VehiclePolicy < ApplicationPolicy
  def index? = membership.present?
  def write? = membership&.can_write? || false
  alias_method :new?, :write?
  alias_method :create?, :write?
  alias_method :edit?, :write?
  alias_method :update?, :write?
  alias_method :archive?, :write?
end
