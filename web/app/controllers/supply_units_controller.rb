# Edit item › a unit list › "＋ New unit…": the household's own unit, saved from the small box under
# the list (new-unit), which then adds it to every unit list on the page and picks it. A word that is
# already there, built in or added before (in either language, one or many: "Tablet" = "tablets"),
# is picked instead of added twice. JSON only: without JavaScript the lists have no "New unit".
class SupplyUnitsController < ApplicationController
  include HouseholdScoped

  def create
    authorize Supply.new(household: Current.household), :create?
    one, other = params.values_at(:one, :other).map { it.to_s.squish }
    return render(json: { error: t(".blank") }, status: :unprocessable_content) if one.empty?

    key = existing(one, other)
    if key && params[:inside].to_s == "true" && !Supplies::Units.valid?(key, Current.household, inside: true)
      return render(json: { error: t(".not_inside", unit: helpers.unit_word(key, :other)) }, status: :unprocessable_content)
    end
    unless key
      unit = Current.household.supply_units.new(one:, other: other.presence || one, created_by: Current.user)
      return render(json: { error: unit.errors.full_messages.to_sentence }, status: :unprocessable_content) unless unit.save
      key = unit.key
    end
    render json: { key:, label: helpers.unit_word(key, :other), added: unit.present? }, status: unit ? :created : :ok
  end

  private

  # The key of a built-in or household unit already called that, in any language
  def existing(*typed)
    typed = typed.compact_blank.map(&:downcase)
    builtin = Supply::UNITS.find do |key|
      I18n.available_locales.any? { |locale| %w[one other].any? { typed.include?(I18n.t("supplies.units.#{key}_#{it}", locale:).downcase) } }
    end
    builtin || Current.household.supply_units.find { typed.include?(it.one.downcase) || typed.include?(it.other.downcase) }&.key
  end
end
