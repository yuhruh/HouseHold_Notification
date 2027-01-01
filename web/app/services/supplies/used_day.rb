module Supplies
  # The Used menu's "When? Today · Yesterday · Other day…": a Used you forgot to tap, saved on the day it
  # happened so History and the forecast line up. What's left now still goes down by the amount.
  # A day can be up to DAYS_BACK back, never in the future, and not before the item's last count ("I have
  # N left") or restock: those numbers were checked, so nothing may slip in before them. Used taps after
  # the day are fine: each one's number moves down by the amount (Supplies::RecordCount).
  class UsedDay
    DAYS_BACK = 30

    # `fixed`: the last count or restock, the moment a past Used can't go before
    Limit = Data.define(:earliest, :fixed)

    def self.limit(supply, today: Date.current)
      fixed = last_fixed(supply)
      earliest = [ today - DAYS_BACK, fixed&.at&.in_time_zone&.to_date ].compact.max
      Limit.new(earliest:, fixed:)
    end

    # The last purchase or count that isn't a Used tap: an Event-like pair (at, kind :restock / :count)
    def self.last_fixed(supply)
      purchase = supply.purchases.reject(&:new_record?).max_by(&:at)
      count = supply.counts.reject { it.new_record? || it.used_one }.max_by(&:at)
      fixed = [ (Fixed.new(at: purchase.at, kind: :restock) if purchase), (Fixed.new(at: count.at, kind: :count) if count) ].compact.max_by(&:at)
      # Nothing saved yet but the number it was added with: that number, when it was given
      fixed || (Fixed.new(at: supply.level_at, kind: :count) if supply.level_at && supply.counts.none?(&:persisted?))
    end

    Fixed = Data.define(:at, :kind)

    # `day` from the menu: "today" / blank → nil (now); "yesterday"; or "other" with a date. A day it
    # can't be is :refused (the menu stops it first; this is for an old page or no JavaScript)
    def self.at(supply, when_param, day_param, today: Date.current)
      day = case when_param.to_s
      when "", "today" then return nil
      when "yesterday" then today - 1
      else Date.iso8601(day_param.to_s) rescue (return :refused)
      end
      return nil if day == today
      limit = limit(supply, today:)
      return :refused if day > today || day < limit.earliest

      # Midday of that day; on the day of the last count or restock, just after it
      noon = Time.zone.local(day.year, day.month, day.day, 12)
      limit.fixed && noon <= limit.fixed.at ? limit.fixed.at + 1.second : noon
    end
  end
end
