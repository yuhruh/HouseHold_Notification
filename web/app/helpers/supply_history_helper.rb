# A supply's history: batches used up, each change, and several Used lines on one day shown as one
module SupplyHistoryHelper
  # History folded: the box in use by its brand alone, "Using Pantene Shampoo" (a name written
  # "brand, size" is cut at the first ", ", so it fits on a phone); with none left, the one used up
  # last, "Pantene Shampoo, 700ml · 24 of 24 bottles used"; with no box, the latest count
  def supply_history_summary(supply, history)
    group = history.groups.first
    if group&.finished?
      t("supplies.show.summary_finished", name: supply_group_name(supply, group), used_of: supply_group_used_of(supply, group))
    elsif group
      t("supplies.show.summary_using", name: supply_group_name(supply, group).split(", ", 2).first)
    elsif (count = history.unchanged.first)
      t("supplies.show.counted_line", left: supply_count(supply, count.level))
    else
      t("supplies.show.no_history")
    end
  end

  # History folded, at the right of the title: what's left in the box in use, "20 bottles left"; nil
  # when no box is in use (all used up, or no purchase yet)
  def supply_history_left(supply, history)
    group = history.groups.first
    t("supplies.show.left_line", left: supply_count(supply, group.left)) if group && !group.finished?
  end

  # "4 of 24 bottles used", or before any is used "2 bottles, none used yet"
  def supply_group_used_of(supply, group)
    return t("supplies.show.group_none_used", total: supply_count(supply, group.total)) if group.used.zero?
    t("supplies.show.group_used_of", used: group.used, total: supply_count(supply, group.total))
  end

  # An earlier day's Used lines in a History box, as one line: what they added up to, and what was left
  # after the last of them (`changes` newest first)
  DayUse = Data.define(:day, :changes) do
    def used = changes.sum { -it.amount }
    def left = changes.first.left
  end

  # A History box's lines, newest first: today every tap keeps its own line (with the time), and on an
  # earlier day two or more Used lines in a row become one DayUse. Restocks, finds and counts stay as
  # they are
  def supply_history_entries(group, today = Date.current)
    used = ->(change) { change.event.is_a?(SupplyCount) && supply_change_kind(group, change) == :used }
    group.changes.slice_when { |newer, older| !(used.(newer) && used.(older) && newer.event.at.to_date == older.event.at.to_date) }
         .flat_map { |run| run.size > 1 && run.first.event.at.to_date != today ? [ DayUse.new(day: run.first.event.at.to_date, changes: run) ] : run }
  end

  # A DayUse's line: "Used 3 · 14 bottles left", as one Used line would say it
  def supply_day_use_line(supply, group, day_use)
    supply_change_line(supply, group, Supplies::Brands::Change.new(event: day_use.changes.first.event, amount: -day_use.used, left: day_use.left))
  end

  # The day at the start of a History line, in a column wide enough for it on one line: "Nov 28" fits
  # 3.5rem, "11月28日" needs 4.75rem
  def supply_day_column = I18n.locale.to_s.start_with?("zh") ? "w-19" : "w-14"

  # A History box's name: its brand, or the item's own name when none was given
  def supply_group_name(supply, group) = group.named? ? group.key : supply.name

  # A History box's tag: In use (the one to use first), In stock, or Used up Nov 22
  def supply_group_state(group, index)
    return t("supplies.show.group_finished", date: l(group.finished_at.to_date, format: :supply_day)) if group.finished?
    index.zero? ? t("supplies.show.group_in_use") : t("supplies.show.group_in_stock")
  end

  # Where a History box came from: "Bought Nov 21 · +24 bottles · NT$530 · Costco · expires Jul 24, 2027",
  # or for stock no purchase explains "On hand Nov 1 · no purchase logged"
  def supply_group_source(supply, group)
    purchase = group.purchase
    return t("supplies.show.no_purchase_source", date: l(group.counted_at.to_date, format: :supply_day)) unless purchase

    safe_join([ t("supplies.show.bought_on", date: l(purchase.purchased_on, format: :supply_day)), "+#{supply_count(supply, purchase.quantity)}",
                supply_cost(purchase), purchase.store.presence,
                (t("supplies.show.expires", date: l(purchase.expires_on, format: :supply_date)) if purchase.expires_on) ].compact, " · ")
  end

  # The badge on a History line: −1, −2, +3
  def supply_change_amount(change) = change.amount.negative? ? "−#{-change.amount}" : "+#{change.amount}"

  # What a History line under its box says happened, from a count (a purchase's own line, "Counted 4
  # when buying more", is :before_purchase):
  # :used      a −1 tap, or a typed count that went down
  # :restocked a count that went up the day this box was bought or logged: the stock just bought
  # :on_hand   the count a box with no purchase started from
  # :found     any other count that went up (two more turned up in the cupboard)
  def supply_change_kind(group, change)
    event = change.event
    return :before_purchase if event.is_a?(SupplyPurchase)
    return :used if change.amount.negative?

    if (purchase = group.purchase)
      day = event.at.to_date
      day.in?([ purchase.purchased_on, purchase.at.to_date ]) ? :restocked : :found
    else
      group.changes.last.equal?(change) ? :on_hand : :found
    end
  end

  # History › fix a −1, under each box: "Bought Nov 21 · expires Dec 31, 2027 · 3 packs left that day"
  def supply_fix_choice_note(supply, choice)
    purchase = choice.purchase
    parts = purchase ? [ t("supplies.show.bought_on", date: l(purchase.purchased_on, format: :supply_day)),
                         (t("supplies.show.expires", date: l(purchase.expires_on, format: :supply_date)) if purchase.expires_on) ]
                     : [ t("supplies.fix.no_purchase") ]
    (parts.compact + [ t("supplies.fix.left_then", left: supply_count(supply, choice.left)) ]).join(" · ")
  end

  # A History line under its box, what happened then what this box had left: "Used 1 · 20 bottles
  # left", "Restocked 6 · 7 packs left", "Found 2 · 9 packs left", "On hand: 5 rolls"; "Counted 4
  # when buying more" for a purchase's count, with its badge; the one that took the last of it says so
  def supply_change_line(supply, group, change)
    kind = supply_change_kind(group, change)
    text =
      case kind
      when :before_purchase then t("supplies.show.before_purchase_line", left: supply_count(supply, change.event.left_before))
      when :on_hand then t("supplies.show.on_hand_line", left: supply_count(supply, change.left))
      else t("supplies.show.#{kind}_line", count: change.amount.abs)
      end
    tail =
      if change.amount.negative? && change.left.zero?
        t("supplies.show.last_ones", count: -change.amount, left: supply_count(supply, -change.amount))
      elsif kind.in?(%i[used restocked found])
        t("supplies.show.left_line", left: supply_count(supply, change.left))
      end
    [ text, tail ].compact.join(" · ")
  end
end
