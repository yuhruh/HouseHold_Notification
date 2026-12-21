module Supplies
  # The words for a unit: a built-in one ("piece", worded by the locale files) or a household's own
  # ("u12", SupplyUnit). Every "3 pieces" and "per piece" in Supplies comes through here, so a unit a
  # household added reads like the built-in ones. Its words are looked up once per request or job.
  module Units
    # What a household can count in, and what can be inside its packs: the built-in units, then its own
    def self.counted_in(household) = Supply::UNITS + own(household).map(&:key)
    def self.inside(household) = Supply::PACK_UNITS + own(household).map(&:key)

    def self.own(household) = household ? household.supply_units.ordered.to_a : []

    def self.custom?(key) = SupplyUnit.id_of(key).present?

    # A built-in unit, or one of this household's own
    def self.valid?(key, household, inside: false)
      return (inside ? Supply::PACK_UNITS : Supply::UNITS).include?(key) unless custom?(key)
      household.present? && household.supply_units.exists?(id: SupplyUnit.id_of(key))
    end

    # "piece" / "pieces" (form :one or :other)
    def self.word(key, form = :one)
      unit = find(key)
      return form == :one ? unit.one : unit.other if unit
      I18n.t("supplies.units.#{builtin(key)}_#{form}")
    end

    # "3 pieces", "1 tablet"
    def self.count(key, count)
      unit = find(key)
      # The household's own words decide one or many, whatever the language's plural rules
      return I18n.t("supplies.units.own_count", count:, word: count == 1 ? unit.one : unit.other) if unit
      I18n.t("supplies.units.#{builtin(key)}", count:)
    end

    # "%{count} pieces", for the pages that fill in the number as it is typed
    def self.template(key, form)
      unit = find(key)
      return I18n.t("supplies.units.own.#{form}", one: unit.one, other: unit.other, count: "%{count}") if unit
      I18n.t("supplies.units.#{builtin(key)}.#{form}")
    end

    # A unit somebody's household removed can't be read any more: it reads as pieces
    def self.builtin(key) = Supply::UNITS.include?(key.to_s) ? key : "piece"

    def self.find(key)
      id = SupplyUnit.id_of(key)
      return unless id
      cache = (Current.supply_units ||= {})
      cache.fetch(id) { cache[id] = SupplyUnit.find_by(id:) }
    end
  end
end
