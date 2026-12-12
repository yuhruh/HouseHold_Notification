# Like vehicles: every member sees fill-ups; owners and co-owners log, fix and delete them
class FillUpPolicy < ApplicationPolicy
  def write? = membership&.can_write? || false
  alias_method :new?, :write?
  alias_method :create?, :write?
  alias_method :edit?, :write?
  alias_method :update?, :write?
  alias_method :destroy?, :write?
  alias_method :scan?, :write?
  alias_method :scanned?, :write?
  alias_method :import?, :write?
end
