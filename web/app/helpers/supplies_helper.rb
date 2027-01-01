# Supplies, shared by every screen: status tones and bars, counts and "N left", the one-line
# summary, use rate, modal links and filter chips. Topics have their own helpers: SupplyBrandsHelper,
# SupplyColorsHelper, SupplyStarsHelper, SupplyPricesHelper and SupplyHistoryHelper.
module SuppliesHelper
  STATUS_ORDER = %i[out buy_now buy_soon expiring ok not_enough_data].freeze

  # Each group has its own colour, soft in dark mode and told apart by lightness as well as hue: red
  # out or buy now, amber buy within 7 days, violet expiring, grey not enough data yet. Fixed hex values
  # with dark: variants, so dark.css's mirrored palette (which turns red-100 and amber-100 into two
  # loud, look-alike browns) doesn't touch them
  TONE = {
    now: { card: "bg-[#fee2e2] dark:bg-[#4b1d1b]", ink: "text-[#991b1b] dark:text-[#ffb4b0]", line: "border-[#991b1b] dark:border-[#ffb4b0]" },
    soon: { card: "bg-[#fef3c7] dark:bg-[#443617]", ink: "text-[#92400e] dark:text-[#f2d995]", line: "border-[#92400e] dark:border-[#f2d995]" },
    expiring: { card: "bg-[#ede9fe] dark:bg-[#302749]", ink: "text-[#5b21b6] dark:text-[#d1c5fa]", line: "border-[#5b21b6] dark:border-[#d1c5fa]" },
    no_data: { card: "bg-[#f3f4f6] dark:bg-[#27292d]", ink: "text-[#374151] dark:text-[#cdd1d8]", line: "border-[#374151] dark:border-[#cdd1d8]" },
    ok: { card: "bg-white dark:bg-[#282228]", ink: "text-[#166534] dark:text-[#9fdcb0]", line: "border-[#166534] dark:border-[#9fdcb0]" }
  }.freeze
  TONE_OF = { out: :now, buy_now: :now, buy_soon: :soon, expiring: :expiring, not_enough_data: :no_data, ok: :ok }.freeze
  BAR = { out: "bg-red-600", buy_now: "bg-red-600", buy_soon: "bg-amber-500", expiring: "bg-violet-500", ok: "bg-green-600", not_enough_data: "bg-gray-400" }.freeze

  # Nothing left as far as the app knows (the count, or the estimate shown, is 0): −1 is off and a
  # pop-up says to restock. A purchase or "I have N left" turns −1 back on
  def supply_used_up?(forecast) = forecast.on_hand_rounded.zero?

  def supply_tone(status, part) = TONE.fetch(TONE_OF.fetch(status)).fetch(part)

  # A unit's word ("piece", or :other "pieces") and a number of it ("3 pieces"), built-in or the
  # household's own (Supplies::Units)
  def unit_word(key, form = :one) = Supplies::Units.word(key, form)
  def unit_count(key, count) = Supplies::Units.count(key, count)
  def unit_template(key, form) = Supplies::Units.template(key, form)

  # The unit lists on the item forms: the built-in units, then the household's own
  def supply_unit_options(inside: false)
    keys = inside ? Supplies::Units.inside(Current.household) : Supplies::Units.counted_in(Current.household)
    keys.map { [ unit_word(it, :other), it ] }
  end

  # The data attributes of a unit list's wrapper for "＋ New unit…" (new-unit; supplies/_new_unit_box)
  def supply_new_unit_data(inside: false)
    { controller: "new-unit", new_unit_url_value: household_supply_units_path(Current.household), new_unit_label_value: t("supplies.new_unit.option"),
      new_unit_preview_value: t("supplies.new_unit.preview", one: unit_count_preview(:one), other: unit_count_preview(:other)),
      new_unit_plural_value: I18n.locale.to_s.start_with?("en"), new_unit_inside_value: inside, new_unit_offline: t("supplies.new_unit.offline") }
  end

  # "1 %{one}" / "30 %{other}", the preview's numbers in this language's word order
  def unit_count_preview(form) = t("supplies.units.own_count", count: form == :one ? 1 : 30, word: "%{#{form}}")

  # "3 rolls", "1 bottle" ("~2 rolls" when it's an estimate between counts)
  def supply_count(supply, count, estimate: false)
    text = unit_count(supply.unit, count)
    estimate && count.positive? ? "~#{text}" : text
  end

  # Counted in packs with a product that comes in a box, each word added up: "17 packs + 1 box"
  def supply_left(supply, forecast)
    left = forecast.on_hand_rounded
    # Only an item counted in packs with a product in another word adds up word by word
    unless forecast.estimated? || !supply.in_packs? || supply.pack_names.empty?
      brands = supply_brands(supply, forecast).list
      words = supply_words_left(supply, brands.to_h { [ it.key, it.left ] }) if brands.sum(&:left) == left
    end
    words || supply_count(supply, left, estimate: forecast.estimated?)
  end

  # Counted in packs, what each brand has left in the word it comes in, added up word by word, the
  # item's own word first: "17 packs + 1 box". Nil when they are all in the item's word
  def supply_words_left(supply, shares)
    return unless supply.in_packs?
    by_word = shares.select { |_, left| left.positive? }.group_by { |key, _| supply.pack_word_for(key) }.transform_values { it.sum(&:last) }
    supply_words(by_word, first: supply.unit) unless by_word.empty? || by_word.keys == [ supply.unit ]
  end

  # { "pack" => 17, "box" => 1 } as "17 packs + 1 box", `first`'s word first
  def supply_words(by_word, first:)
    by_word.sort_by { |word, _| [ word == first ? 0 : 1, Supply::PACKS.index(word) || 9 ] }
           .map { |word, count| unit_count(word, count) }.join(" + ")
  end

  # What the take-one-off button says, in the item's own unit: "Used 1 bottle", "Used 1 roll"
  # With "Used 1 box" as the main button (Supply#takes_box?): "Used 1 box"
  def supply_used_one(supply, box: supply.takes_box?)
    t("supplies.actions.used_one", amount: box ? unit_count(supply.packed_in, 1) : supply_count(supply, 1))
  end

  # What this item's Used usually takes, for "More than usual" in the Used menu (used-pick): the number
  # used most often in its last 10 Used (the smaller one on a tie) and the most at once among them. Nothing
  # before it has 3 Used, so a new item never warns
  def supply_usual_use(supply)
    used = supply.counts.select { it.used_one? && it.persisted? }.max_by(10) { [ it.counted_at, it.id ] }
    return if used.size < 3

    amounts = used.map(&:used_count)
    [ amounts.tally.max_by { |amount, times| [ times, -amount ] }.first, amounts.max ]
  end

  # Counted in pieces, bought in boxes of one size (Supplies::OpenBox): "3 boxes + 12 tablets in the
  # open box", "3 boxes", "12 tablets in the open box" ("~" first when it's an estimate)
  def supply_box_left(box)
    text = if box.full.zero? then t("supplies.open_box.only_open", word: unit_word(box.word), rest: unit_count(box.inner, box.rest))
    elsif box.open? then t("supplies.open_box.left", word: unit_word(box.word), boxes: unit_count(box.word, box.full), rest: unit_count(box.inner, box.rest))
    else unit_count(box.word, box.full)
    end
    box.estimated? ? "~#{text}" : text
  end

  # The All list's Left column: just the number over the bar ("9", "~2" for an estimate), like the Total
  # at the bar's other end; a screen reader still gets the unit ("9 bottles")
  def supply_left_number(supply, forecast)
    count = forecast.on_hand_rounded
    number = forecast.estimated? && count.positive? ? "~#{number_with_delimiter(count)}" : number_with_delimiter(count)
    safe_join([ tag.span(number, aria: { hidden: true }), tag.span(supply_left(supply, forecast), class: "sr-only") ])
  end

  # The count before a Used, struck through: "~~8~~ → 7" in the Used question and, for the 8 seconds
  # its ✓ line shows, by the item's number (supplies/used_flash)
  def supply_was(count) = tag.s(number_with_delimiter(count), class: "font-bold text-gray-500")

  # Just after a Used (`line` with `was`, the count before it): the row, card or Forecast card turns
  # green and shows the change, for as long as its ✓ line shows (used-line takes data-used-flash off).
  # In the list's Left column "~~8~~ → " goes before the number (supply_was_prefix); on a card and the
  # Forecast card a small chip "~~8~~ → 7" after its headline (supply_was_chip)
  # Why a past day can't be picked for a Used (Supplies::UsedDay): "Pick Dec 20 or later: you restocked
  # on Dec 20", or the 30 days when that's what stops it
  def supply_used_day_refused(supply, limit = Supplies::UsedDay.limit(supply))
    fixed = limit.fixed
    return t("supplies.used_when.days_back", count: Supplies::UsedDay::DAYS_BACK) unless fixed && fixed.at.in_time_zone.to_date == limit.earliest
    t("supplies.used_when.after_#{fixed.kind}", day: l(limit.earliest, format: :supply_day))
  end

  # "✓ Last used: Rita · 2 bottles · Jan 01" above an item's buttons: the newest Used tap, by the day it
  # happened (a past day picked with When? shows that day), and who tapped it. So anyone at home can see
  # whether it was logged. Nothing for an item nobody has tapped Used on. Hidden while the ✓ line with Undo
  # shows (supplies/used_line), which says the same; the next render shows the new one
  def supply_last_used(supply, extra_class = nil)
    count = supply.counts.select { it.used_one && it.persisted? }.max_by { [ it.counted_at, it.id ] }
    return unless count

    parts = [ (member_name(count.created_by) if count.created_by), supply_count(supply, count.used_count), l(count.counted_at.to_date, format: :supply_day) ]
    check = tag.svg(tag.path(d: "M5 12l5 5L20 7"), "aria-hidden": true, class: "mt-px h-4 w-4 shrink-0", viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", "stroke-width": 3, "stroke-linecap": "round", "stroke-linejoin": "round")
    tag.p(safe_join([ check, tag.span(safe_join([ tag.span(t("supplies.last_used.label"), class: "font-extrabold whitespace-nowrap"), t("supplies.last_used.after_label"), supply_parts(parts) ]), class: "min-w-0") ]),
          data: { last_used: true }, class: "flex items-start gap-1.5 text-[13px]/[18px] font-bold text-emerald-900 [li:has([data-controller~=used-line])_&]:hidden #{extra_class}")
  end

  def supply_used_flash(line) = ("data-used-flash" if line&.dig(:was))

  def supply_was_prefix(line)
    return unless line&.dig(:was)
    tag.span(safe_join([ supply_was(line[:was]), " → " ]), data: { used_was: true })
  end

  def supply_was_chip(line, now)
    return unless line&.dig(:was)
    tag.span(safe_join([ supply_was(line[:was]), " → ", tag.span(number_with_delimiter(now), class: "font-extrabold") ]),
             data: { used_was: true }, class: "ml-2 inline-block rounded-lg bg-emerald-100 px-2 py-0.5 align-middle text-sm font-bold whitespace-nowrap text-emerald-900")
  end

  # "Total: 25 bottles" over the right end of the stock bar (the bar's full length); in the lists just
  # "Total: 25", the unit is right beside it. Nothing for an empty item nobody has bought yet
  def supply_total(supply, forecast, unit: true)
    total = forecast.full_stock
    return unless total.positive?

    tag.span(t("supplies.total", total: unit ? supply_count(supply, total) : number_with_delimiter(total)), class: "whitespace-nowrap text-gray-600 #{unit ? 'text-sm' : 'text-xs'} font-semibold")
  end

  def supply_badge(status)
    tag.span(t("supplies.status.#{status}"), class: "whitespace-nowrap rounded-full border-[1.5px] px-2 py-0.5 text-[11px] font-bold #{supply_tone(status, :card)} #{supply_tone(status, :ink)} #{supply_tone(status, :line)}")
  end

  # Parts joined with " · " where the line may break only after a dot, so a dot never starts a line.
  # Each text part stays whole (a store name, a price) unless listed in `wrap` (a long product name);
  # a part that is already HTML (another price line) keeps its own breaks. Nils are left out
  def supply_parts(parts, wrap: [])
    parts = parts.compact.map do |part|
      part.html_safe? || wrap.include?(part) ? part : tag.span(part, class: "whitespace-nowrap")
    end
    safe_join(parts, PART_SEPARATOR)
  end

  PART_SEPARATOR = "\u00A0· ".freeze

  # The one-line summary under a list item: the run-out and buy-by dates, expiry, or what to do next
  def supply_line(supply, forecast)
    if (expiring = forecast.expiring) && %i[expiring ok].include?(forecast.status)
      t("supplies.line.expiring", left: supply_count(supply, expiring.left_at_expiry), date: l(expiring.expires_on, format: :short))
    elsif forecast.out? && forecast.enough_data?
      t("supplies.line.out")
    elsif forecast.run_out_on && forecast.needs_buying?
      t("supplies.line.runs_out_buy_by", date: l(forecast.run_out_on, format: :short), buy_by: l([ forecast.buy_by, forecast.today ].max, format: :short))
    elsif forecast.run_out_on
      t("supplies.line.runs_out", date: l(forecast.run_out_on, format: :short))
    elsif forecast.at_alert_level?
      t("supplies.line.at_alert_level", count: supply.alert_when_left)
    else
      t("supplies.line.not_enough_data", button: supply_used_one(supply))
    end
  end

  def supply_line_class(forecast) = forecast.status == :ok ? "text-gray-700" : supply_tone(forecast.status, :ink)

  # Opens in a dialog on a computer, as its own page on a phone (modal_link_controller)
  def modal_link_data = { controller: "modal-link", action: "click->modal-link#route" }

  # This page was loaded into the layout's "modal" frame (a dialog on a computer)
  def in_modal? = turbo_frame_request_id == "modal"

  # Cancel: closes the dialog, or goes back on its own page
  def modal_cancel(path)
    return cancel_link(path) unless in_modal?
    tag.button(type: "button", data: { action: "modal#close" }, class: "btn-press inline-flex cursor-pointer items-center gap-1.5 rounded-xl bg-amber-100 px-3.5 py-2 font-medium text-amber-900") do
      safe_join([ tag.span("✕", "aria-hidden": "true"), tag.span(t("records.form.cancel")) ])
    end
  end

  # "about 3 a week", or "about 1 every 5 days" for slower ones
  def supply_rate(supply, forecast) = supply_rate_text(supply, forecast.rate)

  # "about 7 bottles a week", "about 1 bottle every 12 days": a rate in units per day
  def supply_rate_text(supply, rate)
    per_week = rate * 7
    if per_week >= 1
      t("supplies.show.rate_week", amount: supply_count(supply, per_week.round))
    else
      t("supplies.show.rate_days", amount: supply_count(supply, 1), days: (1 / rate).round)
    end
  end

  # A filter on Supplies › All: a switch. Chosen it is blue with a ✕, and its link leads to the list
  # without it; otherwise the link adds it to the ones already chosen
  # category: a supply category's chip, in its colour (a light fill; filled in when chosen).
  # group_start: the first of the next colour, a little further from the one before it
  def supply_filter_chip(label, path, chosen:, count: nil, category: nil, group_start: false)
    tone = if category
      look = supply_category_tone(category)
      chosen ? "#{look[:edge]} #{look[:solid]} font-bold text-[#fff] dark:brightness-[0.85]" : "#{look[:line]} #{look[:fill]} #{look[:ink]} font-semibold dark:brightness-[0.85]"
    else
      chosen ? "border-blue-700 bg-blue-100 font-bold text-blue-900" : "border-(--card-line) bg-white font-semibold"
    end
    link_to path, class: "inline-flex min-h-9 items-center gap-1 rounded-full border-2 px-3 text-sm #{tone} #{'ml-2' if group_start}", "aria-current": (chosen ? "true" : nil) do
      parts = [ tag.span(label) ]
      parts << tag.span(count, class: "font-extrabold") if count
      if chosen
        parts << tag.svg(tag.path(d: "M6 6l12 12M18 6L6 18"), class: "h-4 w-4", viewBox: "0 0 24 24", fill: "none", stroke: "currentColor",
                         "stroke-width": "2.6", "stroke-linecap": "round", "aria-hidden": "true")
        parts << tag.span(t("supplies.index.chosen"), class: "sr-only")
      end
      safe_join(parts, " ")
    end
  end

  # The data for the element holding an Expires field and its "work it out" box (supplies/_expiry_calc)
  def supply_expiry_calc_data
    words = { done: t("supplies.expiry_calc.done") }
    %w[days months years].each { |u| words[u] = { one: t("supplies.expiry_calc.unit_words.#{u}", count: 1), other: t("supplies.expiry_calc.unit_words.#{u}", count: 2) } }
    { controller: "expiry-calc", expiry_calc_locale_value: I18n.locale, expiry_calc_words_value: words.to_json }
  end

  # The Expires date field's own data: typing in it keeps that date
  def supply_expires_field_data = { expiry_calc_target: "expires", action: "input->expiry-calc#typed" }
end
