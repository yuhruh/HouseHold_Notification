# Supplies' "out a while" card (supplies/tidy): the items ticked there are archived together,
# the ones left unticked are kept (kept_at), so the card doesn't list them again until they run out
# again. Back on Supplies, a ✓ line says what was done, with Undo (destroy), which puts them all back.
# Archive on an item's page brings the same line (SuppliesController#archive)
class Supplies::TidiesController < ApplicationController
  include HouseholdScoped

  # Out this many days or more: listed on the card
  DAYS = 21

  def create
    authorize Supply, :archive?
    shown = Current.household.supplies.active.where(id: Array(params[:shown]))
    ticked = shown.where(id: Array(params[:ids])).to_a
    kept = shown.where.not(id: ticked.map(&:id)).to_a
    Supply.transaction do
      ticked.each { it.update!(archived_at: Time.current) }
      kept.each { it.update!(kept_at: Time.current) }
    end
    flash[:archived] = { "ids" => ticked.map(&:id), "kept" => kept.map(&:id) }
    redirect_to household_supplies_path(Current.household, tab: "all")
  end

  # Undo: the archived ones back on the list, the kept ones listed on the card again
  def destroy
    authorize Supply, :archive?
    supplies = Current.household.supplies
    back = supplies.where(id: Array(params[:ids])).where.not(archived_at: nil).to_a
    Supply.transaction do
      back.each { it.update!(archived_at: nil) }
      supplies.where(id: Array(params[:kept])).find_each { it.update!(kept_at: nil) }
    end
    notice = if back.one? then t("supplies.archive.restored", item: back.first.name)
    elsif back.any? then t(".restored", count: back.size)
    else t(".undone")
    end
    redirect_to household_supplies_path(Current.household, tab: "all"), notice:
  end

  # The items on the card: out DAYS or more and not kept since they ran out, the longest out first
  def self.listed(all, today)
    all.filter_map do |supply, forecast|
      since = forecast.out_since
      next unless since && since <= today - DAYS
      next if supply.kept_at && supply.kept_at.to_date >= since
      [ supply, since ]
    end.sort_by { |supply, since| [ since, supply.name ] }
  end
end
