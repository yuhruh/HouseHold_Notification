# Vehicles: icons, colours, prices per litre, the chart options (ECharts, chart_controller) and the
# Overview's sentences
module VehiclesHelper
  # Each vehicle keeps its colour on every chart; neighbours differ in lightness, not only hue
  COLORS = %w[#1d4ed8 #fb923c #0f766e #a78bfa #a16207 #f472b6].freeze
  LOW_COLOR = "#fb923c".freeze

  def vehicle_color(vehicle, vehicles) = COLORS[(vehicles.index(vehicle) || 0) % COLORS.size]

  # The drawn car and scooter are wider than tall: a little wider than size, as tall as size. In the
  # vehicle's shape (a car: hatchback or sedan) and color (Vehicle::COLORS) when it has one, else the black
  # car or yellow scooter
  def vehicle_icon(vehicle_or_kind, size: 20, css: "shrink-0", color: nil, style: nil, **html)
    kind, color, style = if vehicle_or_kind.is_a?(Vehicle)
      [ vehicle_or_kind.kind, vehicle_or_kind.color, vehicle_or_kind.body_style ]
    else
      [ vehicle_or_kind.to_s, color, style ]
    end
    image_tag(vehicle_picture(kind, color, style), alt: "", width: (size * 1.4).round, height: size, class: "#{css} object-contain", **html)
  end

  # icons/vehicles/sedan_red.png, scooter_red.png; no color: icons/sedan.png, hatchback.png or scooter.png.
  # A car with no style is a hatchback
  def vehicle_picture(kind, color = nil, style = nil)
    name = vehicle_picture_key(kind, style)
    color.blank? ? "icons/#{name}.png" : "icons/vehicles/#{name}_#{color}.png"
  end

  def vehicle_picture_key(kind, style = nil)
    return "scooter" if kind.to_s == "scooter"

    Vehicle::BODY_STYLES.include?(style.to_s) ? style.to_s : "hatchback"
  end

  # The Vehicles tab, the header's Vehicles link and the Vehicles title: the household's own vehicle, in Vehicles
  # order (archived ones don't count). The first car in its style and color; with no car, the first scooter;
  # with none, the plain hatchback. A path under icons/, e.g. "vehicles/suv_silver.png"; once per request
  def vehicles_tab_picture(household)
    @vehicles_tab_pictures ||= {}
    @vehicles_tab_pictures[household&.id] ||= begin
      kinds = household ? household.vehicles.active.ordered.pluck(:kind, :color, :body_style) : []
      kind, color, style = kinds.find { it.first == "car" } || kinds.first
      (kind ? vehicle_picture(kind, color, style) : "icons/hatchback.png").delete_prefix("icons/")
    end
  end

  # Every picture's URL, by shape (hatchback, sedan, scooter) and color ("" for none), for the form's live
  # preview (vehicle_color_controller)
  def vehicle_pictures
    [ *Vehicle::BODY_STYLES, "scooter" ].index_with do |name|
      kind = name == "scooter" ? "scooter" : "car"
      [ "", *Vehicle::COLORS.keys ].index_with { image_path(vehicle_picture(kind, it, name)) }
    end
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

  FUEL_BRAND_COLORS = { "cpc" => "bg-blue-700", "formosa" => "bg-red-600", "national" => "bg-orange-600", "fu_mao" => "bg-teal-700",
                        "taiya" => "bg-violet-600", "shanlong" => "bg-lime-700", "beiji" => "bg-yellow-700", "uni_president" => "bg-pink-700",
                        "taisugar" => "bg-sky-700" }.freeze

  # A gas station brand's square: 中油 on blue, 台塑 on red…; any other brand grey
  def fuel_brand_badge(brand, size: "h-8 w-8 text-[11px]")
    brand = brand.presence_in(FillUp::BRANDS) || "other"
    tag.span(t("fill_ups.brand_short.#{brand}"), aria: { hidden: true },
             class: "inline-flex #{size} shrink-0 items-center justify-center rounded-lg font-black leading-none text-white #{FUEL_BRAND_COLORS.fetch(brand, 'bg-gray-500')}")
  end

  # Under a Where button: last time's discount there ("自助加油 · −NT$0.8/L"), or none
  def station_discount_note(discount, currency)
    return t("fill_ups.form.no_discount_short") unless discount
    off = discount[:mode] == "total" ? "−#{money(discount[:value], currency)}" : "−#{money(discount[:value], currency, exact: true)}/L"
    [ discount[:kind], off ].compact.join(" · ")
  end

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

  # Overview's vehicle card: the last tank's km/L against the tanks before it (up to 5), as
  # [status, km/L, usual km/L]. :none before any measured tank, :first with only one; else :better or
  # :worse when 3% or more off the usual, :usual in between
  def tank_status(tanks)
    last = tanks.last
    return [ :none, nil, nil ] unless last
    return [ :first, last.km_per_litre, nil ] if tanks.tanks.size < 2
    others = tanks.tanks.values[0...-1].last(Vehicles::Tanks::RECENT)
    usual = others.sum(&:km).to_d / others.sum(&:litres)
    change = (last.km_per_litre - usual) / usual
    status = if change >= 0.03 then :better elsif change <= -0.03 then :worse else :usual end
    [ status, last.km_per_litre, usual ]
  end

  # The chip under a card's km/L: ▲ better (blue), ▼ lower (amber), about usual (grey); arrow and words,
  # so it never relies on colour alone
  def tank_chip(status, usual)
    css = "inline-flex items-center rounded-full border-[1.5px] px-2 text-xs leading-5 font-bold whitespace-nowrap"
    case status
    when :better then tag.span(t("vehicles.overview.better", avg: km_per_litre(usual)), class: "#{css} border-blue-900 bg-blue-100 text-blue-900")
    when :worse then tag.span(t("vehicles.overview.worse", avg: km_per_litre(usual)), class: "#{css} border-amber-600 bg-amber-100 text-amber-900")
    when :usual then tag.span(t("vehicles.overview.usual"), class: "#{css} border-gray-400 bg-gray-100 text-gray-700")
    end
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
