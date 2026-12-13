# Vehicles: icons, colours, prices per litre, the chart options (ECharts, chart_controller) and the
# Overview's sentences
module VehiclesHelper
  # Each vehicle keeps its colour on every chart; neighbours differ in lightness, not only hue
  COLORS = %w[#1d4ed8 #fb923c #0f766e #a78bfa #a16207 #f472b6].freeze
  LOW_COLOR = "#fb923c".freeze

  def vehicle_color(vehicle, vehicles) = COLORS[(vehicles.index(vehicle) || 0) % COLORS.size]

  # The drawn car and scooter (icons/car.png, icons/scooter.png) are wider than tall: a little wider
  # than size, as tall as size
  def vehicle_icon(vehicle_or_kind, size: 20, css: "shrink-0")
    kind = vehicle_or_kind.is_a?(Vehicle) ? vehicle_or_kind.kind : vehicle_or_kind.to_s
    image_tag("icons/#{kind == "scooter" ? "scooter" : "car"}.png", alt: "", width: (size * 1.4).round, height: size, class: "#{css} object-contain")
  end

  # The drawn pump and e-invoice (icons/log_fuel.png): logging a fill-up
  def fuel_icon(css: "h-8 w-8 shrink-0 object-contain") = image_tag("icons/log_fuel.png", alt: "", class: css)

  # The drawn pump, piggy bank and discount (icons/fuel_saving.png): what fuel costs and what discounts save
  def fuel_saving_icon(css: "h-8 w-8 shrink-0 object-contain") = image_tag("icons/fuel_saving.png", alt: "", class: css)

  # Export…'s sheet: each vehicle's fill-ups in each of the dates, and the words of its line
  # (vehicle_export_controller), as data attributes of the element the controller is on
  def vehicle_export_data(choice)
    words = { both: t("vehicles.export.line_both"), fill_ups: t("vehicles.export.line_fill_ups"), analysis: t("vehicles.export.line_analysis"),
              vehicles: t("vehicles.export.line_vehicles"), tick_what: t("vehicles.export.tick_what"), tick_vehicle: t("vehicles.export.tick_vehicle"),
              nothing: t("vehicles.export.nothing"),
              dates: { this_year: t("vehicles.export.dates_this_year", year: choice.today.year), last_year: t("vehicles.export.dates_this_year", year: choice.last_year),
                       last_12: t("vehicles.export.dates_last_12"), all: t("vehicles.export.dates_all") } }
    { vehicle_export_counts_value: choice.counts.to_json, vehicle_export_words_value: words.to_json }
  end

  def member_name(user) = user.display_name.presence || user.email_address.to_s.split("@").first

  def fuel_label(fuel) = t("vehicles.fuels.#{fuel}")

  # NT$29.1: a price per litre, to one decimal
  def per_litre(amount, currency)
    return "–" if amount.nil?
    "#{(Supplies::Currency[currency] || Supplies::Currency['TWD']).symbol}#{number_with_precision(amount, precision: 1)}"
  end

  # NT$1 / NT$1.25: a discount per litre, cents only when there are any
  def per_litre_cents(amount, currency)
    symbol = (Supplies::Currency[currency] || Supplies::Currency["TWD"]).symbol
    "#{symbol}#{number_with_precision(amount, precision: 2, strip_insignificant_zeros: true)}"
  end

  def km(number) = number_with_delimiter(number.to_i)
  def km_per_litre(value) = value ? number_with_precision(value, precision: 1) : "–"

  # ▲ 0.3 (orange) / ▼ 0.2 (blue) / same (grey): arrow and number, so it never relies on colour alone
  def price_change_tag(change)
    return unless change
    css = "inline-flex items-center gap-0.5 rounded-full border-[1.5px] px-1.5 text-[11.5px] font-bold leading-[17px] whitespace-nowrap"
    case change.direction
    when :up then tag.span("▲ #{number_with_precision(change.delta, precision: 1)}", class: "#{css} border-orange-700 bg-orange-50 text-orange-900")
    when :down then tag.span("▼ #{number_with_precision(change.delta.abs, precision: 1)}", class: "#{css} border-blue-700 bg-blue-50 text-blue-900")
    else tag.span(t("vehicles.fill_ups.same"), class: "#{css} border-gray-500 bg-gray-100 text-gray-700")
    end
  end

  # The grey line under a price change: whether the pump price moved, the discount did, or both
  def price_change_reason(change, currency)
    return unless change&.reason
    amount = per_litre(change.pump_delta.abs, currency)
    case change.reason
    when :pump then t("vehicles.fill_ups.why.pump_#{change.pump_delta.positive? ? 'up' : 'down'}", amount:)
    when :both then t("vehicles.fill_ups.why.both_#{change.pump_delta.positive? ? 'up' : 'down'}", amount:)
    when :discount
      key = change.discount_smaller? ? "discount_smaller" : "discount_bigger"
      t("vehicles.fill_ups.why.#{key}", now: per_litre_cents(change.discount_now, currency), before: per_litre_cents(change.discount_before, currency))
    end
  end

  # "Your car" for the household's only car, else the vehicle's name
  def vehicle_subject(vehicle)
    vehicle.display_name == vehicle.kind_label ? t("vehicles.sentences.your_#{vehicle.kind}") : vehicle.display_name
  end

  # Who the totals are about: a vehicle, both vehicles, or "your 3 vehicles"
  def vehicles_who(vehicles)
    case vehicles.size
    when 1 then vehicle_subject(vehicles.first)
    when 2 then t("vehicles.sentences.both")
    else t("vehicles.sentences.many", count: vehicles.size)
    end
  end

  # Overview: the month (or year) in plain sentences, each [icon kind, html]
  def vehicle_sentences(summary)
    currency = Current.household.default_currency
    lines = []
    summary.vehicles.reject(&:archived?).first(3).each do |vehicle|
      tanks = summary.tanks(vehicle)
      name = vehicle_subject(vehicle)
      lines << [ vehicle.kind, tank_sentence(tanks, name) ]
    end
    period = t("vehicles.sentences.this_#{summary.period}")
    if summary.fill_ups.any?
      spent = t("vehicles.sentences.spent_html", amount: money(summary.spent, currency), who: vehicles_who(summary.vehicles), period:)
      spent = safe_join([ spent, " ", t("vehicles.sentences.previous_#{summary.period}", amount: money(summary.previous_spent, currency)) ]) if summary.previous_spent.positive?
      lines << [ :fuel, spent ]
      if summary.saved.positive?
        kind = summary.fill_ups.select { it.saved.positive? && it.discount_kind }.group_by(&:discount_kind).max_by { |_, list| list.sum(&:saved) }&.first
        saved = t("vehicles.sentences.saved_html", amount: money(summary.saved, currency))
        saved = safe_join([ saved, " ", t("vehicles.sentences.saved_most", kind:) ]) if kind
        lines << [ :money, saved ]
      end
    else
      lines << [ :fuel, t("vehicles.sentences.nothing_#{summary.period}") ]
    end
    readings = summary.vehicles.reject(&:archived?).map { t("vehicles.sentences.odometer_html", name: it.display_name, km: km(it.odometer)) }
    lines << [ :gauge, safe_join(readings, " · ") ] if readings.any?
    lines
  end

  def tank_sentence(tanks, name)
    last = tanks.last
    return t("vehicles.sentences.tank_none_html", name:) unless last
    kml = km_per_litre(last.km_per_litre)
    return t("vehicles.sentences.tank_first_html", name:, kml:) if tanks.tanks.size < 2
    others = tanks.tanks.values[0...-1].last(Vehicles::Tanks::RECENT)
    usual = others.sum(&:km).to_d / others.sum(&:litres)
    change = (last.km_per_litre - usual) / usual
    key = if change >= 0.03 then "tank_better_html" elsif change <= -0.03 then "tank_worse_html" else "tank_usual_html" end
    t("vehicles.sentences.#{key}", name:, kml:, avg: km_per_litre(usual))
  end

  # The side-by-side bars: spend per month, one bar per vehicle; a bar opens that vehicle's month
  def spend_chart(summary)
    currency = Current.household.default_currency
    vehicles = summary.vehicles
    spend = summary.spend_by_month
    labels = summary.months.map { l(it, format: :vehicle_chart_month) }
    series = vehicles.map do |vehicle|
      { name: vehicle.display_name, type: "bar", barGap: "10%", itemStyle: { color: vehicle_color(vehicle, vehicles), borderRadius: [ 3, 3, 0, 0 ] },
        data: spend[vehicle].each_with_index.map { |amount, i| { value: amount.to_f, url: household_vehicles_path(Current.household, view: "fill_ups", vehicle: vehicle.id, month: summary.months[i].strftime("%Y-%m"), anchor: "month-#{summary.months[i].strftime('%Y-%m')}") } } }
    end
    option = { tooltip: { trigger: "axis" }, legend: { bottom: 0 }, grid: { left: 8, right: 8, top: 16, bottom: 36, containLabel: true },
               xAxis: { type: "category", data: labels }, yAxis: { type: "value" }, series: }
    table = { columns: labels, rows: vehicles.map { [ it.display_name, spend[it].map { |v| money(v, currency) } ] } }
    [ option, table ]
  end

  # km/L per measured tank for one vehicle: the average as a dashed line, a tank 5% or more under it orange.
  # The axis starts a little under the lowest tank, so every bar shows
  def km_chart(tanks)
    list = tanks.tanks.values.last(12)
    labels = list.map { l(it.fill_up.filled_on, format: :vehicle_day) }
    values = list.map { it.km_per_litre.round(1).to_f }
    average = tanks.average.round(1).to_f
    data = list.zip(values).map { |tank, value| { value:, itemStyle: { color: tanks.low_percent(tank.fill_up) ? LOW_COLOR : COLORS.first } } }
    option = { tooltip: { trigger: "axis" }, grid: { left: 8, right: 8, top: 16, bottom: 8, containLabel: true },
               xAxis: { type: "category", data: labels }, yAxis: { type: "value", min: [ values.min, average ].min.floor - 1 },
               series: [ { name: "km/L", type: "bar", data:, barMaxWidth: 48 },
                         { name: t("vehicles.analysis.average"), type: "line", data: Array.new(values.size, average), symbol: "none",
                           lineStyle: { type: "dashed", color: "#1e3a8a", width: 2 }, itemStyle: { color: "#1e3a8a" } } ] }
    table = { columns: labels, rows: [ [ "km/L", list.map { km_per_litre(it.km_per_litre) } ] ] }
    [ option, table ]
  end

  # Price per litre for one fuel: the pump price (dashed grey) and what you paid after discounts
  def price_chart(summary, fuel)
    currency = Current.household.default_currency
    labels = summary.months.map { l(it, format: :vehicle_chart_month) }
    prices = summary.price_by_month(fuel)
    pump, paid = prices.map(&:first), prices.map(&:last)
    known = (pump + paid).compact
    axis = known.any? ? { min: known.min.floor - 1, max: known.max.ceil + 1 } : {}
    option = { tooltip: { trigger: "axis" }, legend: { bottom: 0 }, grid: { left: 8, right: 8, top: 16, bottom: 36, containLabel: true },
               xAxis: { type: "category", data: labels }, yAxis: { type: "value", **axis },
               series: [ { name: t("vehicles.analysis.pump"), type: "line", connectNulls: true, data: pump.map { it&.to_f }, lineStyle: { type: "dashed", color: "#6b7280" }, itemStyle: { color: "#6b7280" } },
                         { name: t("vehicles.analysis.paid"), type: "line", connectNulls: true, data: paid.map { it&.to_f }, lineStyle: { width: 3, color: "#1e3a8a" }, itemStyle: { color: "#1e3a8a" } } ] }
    table = { columns: labels, rows: [ [ t("vehicles.analysis.pump"), pump.map { per_litre(it, currency) } ], [ t("vehicles.analysis.paid"), paid.map { per_litre(it, currency) } ] ] }
    [ option, table ]
  end
end
