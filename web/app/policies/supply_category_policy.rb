# Owners and co-owners add, rename and archive the ledger's supply categories; "Other" always stays.
# Anyone in the household, viewers too, can give one their own colour
class SupplyCategoryPolicy < ApplicationPolicy
  def own_color? = membership.present?

  def write? = membership&.can_write? || false
  alias_method :new?, :write?
  alias_method :create?, :write?
  alias_method :edit?, :write?
  alias_method :update?, :write?

  def archive? = write? && !record.fallback?
  alias_method :destroy?, :archive?
end
