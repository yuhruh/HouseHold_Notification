# The 📊 Stats page's small pieces: "x / y" with a percentage only once there are 20 or more (with a
# handful, 1 more swings it by 30%), the change from the period before, flags, bar labels and the
# ECharts options of its three charts
module Admin::StatsHelper
  COLORS = { "bars" => "#3b82f6", "growth" => "#0d9488", "direct" => "#64748b", "search" => "#2563eb", "social" => "#d97706",
             "referral" => "#7c3aed", "campaign" => "#059669", "invitation" => "#db2777", "internal" => "#94a3b8" }.freeze

  def stats_ratio(value, total)
    return tag.span(value, class: "font-extrabold") if total.nil?
    return tag.span(t("admin.stats.show.nothing"), class: "text-gray-500") if total.zero?

    percent = (tag.span(" (#{(100.0 * value / total).round}%)", class: "text-sm text-gray-600") if total >= 20)
    safe_join([ tag.span(value, class: "font-extrabold"), tag.span(" / #{total}", class: "text-gray-600"), percent ].compact)
  end

  # ↑ 2 green, ↓ 1 grey (not red: with a few people, one less is normal), or "same"
  def stats_change(tile, stats)
    return if tile.previous.nil?

    before = t("admin.stats.show.before.#{stats.period}")
    diff = tile.value - tile.previous
    if diff.zero? then tag.span(t("admin.stats.show.same", before:), class: "text-xs text-gray-600")
    elsif diff.positive? then tag.span("↑ #{diff} #{before}", class: "text-xs font-semibold text-green-700")
    else tag.span("↓ #{-diff} #{before}", class: "text-xs text-gray-600")
    end
  end

  def stats_flag(code)
    code ? code.chars.map { (it.ord + 127_397).chr(Encoding::UTF_8) }.join : "🌐"
  end

  def stats_country(row)
    return t("admin.stats.show.countries.unknown") unless row[:code]

    t("admin.stats.show.country_names.#{row[:code]}", default: row[:name] || row[:code])
  end

  # The map: each country shaded by its count of people or visitors (5 shades, the most is the darkest),
  # with its name and count on hover; countries with none stay grey
  def stats_world_map(rows, metric)
    counts = rows.select { it[:code] }.to_h { [ it[:code], it[metric] ] }
    top = counts.values.max.to_i
    shades = %w[fill-blue-200 fill-blue-300 fill-blue-500 fill-blue-700 fill-blue-900]
    by_code = rows.index_by { it[:code] }
    tag.svg(viewBox: "0 0 #{WorldMap::WIDTH} #{WorldMap::HEIGHT}", class: "mx-auto h-auto w-full max-w-4xl", role: "img",
      "aria-label": t("admin.stats.show.countries.map_#{metric}")) do
      safe_join(WorldMap.paths.map do |code, d|
        count = counts[code].to_i
        shade = count.positive? ? shades[[ (shades.size * count / top.to_f).ceil - 1, 0 ].max] : "fill-gray-200"
        name = stats_country(by_code[code] || { code:, name: Analytics::DimCountry.name_of(code) })
        tag.path(d:, class: "#{shade} stroke-white", "stroke-width": 0.15) { tag.title("#{name}: #{count}") }
      end)
    end
  end

  def stats_bucket_label(day, stats)
    stats.bucket == :month ? day.strftime("%Y-%m") : "#{day.month}/#{day.day}"
  end

  def stats_seconds(seconds)
    return "—" if seconds.nil?

    seconds < 60 ? t("admin.stats.show.seconds", count: seconds) : t("admin.stats.show.minutes", minutes: seconds / 60, seconds: seconds % 60)
  end

  def stats_page_name(page) = t("admin.stats.show.pages.#{page}", default: page)

  def stats_source_name(source, kind)
    %w[direct invitation internal].include?(source) ? t("admin.stats.show.kinds.#{source}") : source
  end

  # A place from Analytics::Warehouse.place: its brand's name and colour, else the kind's (a site is itself)
  PLACE_NAMES = { "linkedin" => "LinkedIn", "line" => "LINE", "facebook" => "Facebook", "instagram" => "Instagram", "x" => "X",
                  "threads" => "Threads", "google" => "Google", "bing" => "Bing", "youtube" => "YouTube" }.freeze
  PLACE_COLORS = { "all" => "#3b82f6", "other" => "#9ca3af", "linkedin" => "#0a66c2", "line" => "#06c755", "facebook" => "#1877f2",
                   "instagram" => "#e1306c", "x" => "#111827", "threads" => "#111827", "google" => "#ea4335", "youtube" => "#ff0000" }.freeze

  def stats_place_name(place, kind)
    return t("admin.stats.show.places.#{place}") if %w[all other].include?(place)

    PLACE_NAMES[place] || stats_source_name(place, kind)
  end

  def stats_place_color(place, kind) = PLACE_COLORS[place] || COLORS[kind] || COLORS["referral"]

  # Households in use as bars, people in use as a line over them: more people than households is a
  # household used by several of its members
  def stats_in_use_option(households, people, stats)
    { grid: { left: 36, right: 16, top: 36, bottom: 28 }, tooltip: { trigger: "axis" }, legend: { top: 0 },
      xAxis: { type: "category", data: households.keys.map { stats_bucket_label(it, stats) } },
      yAxis: { type: "value", minInterval: 1 },
      series: [
        { type: "bar", name: t("admin.stats.show.tiles.households"), data: households.values,
          itemStyle: { color: COLORS["bars"], borderRadius: [ 4, 4, 0, 0 ] }, label: { show: true, position: "insideTop", color: "#fff", fontWeight: "bold" } },
        { type: "line", name: t("admin.stats.show.tiles.people"), data: households.keys.map { people[it].to_i }, symbolSize: 8,
          itemStyle: { color: COLORS["growth"] }, lineStyle: { width: 2.5 }, label: { show: true, position: "top", color: COLORS["growth"], fontWeight: "bold" } }
      ] }
  end

  def stats_growth_option(points)
    { grid: { left: 36, right: 16, top: 16, bottom: 28 }, tooltip: { trigger: "axis" },
      xAxis: { type: "category", data: points.map { "#{it[0].month}/#{it[0].day}" } },
      yAxis: { type: "value", minInterval: 1 },
      series: [ { type: "line", step: "end", name: t("admin.stats.show.charts.growth"), data: points.map(&:last), symbolSize: 7,
                  itemStyle: { color: COLORS["growth"] }, areaStyle: { opacity: 0.12 } } ] }
  end

  def stats_visitors_option(data, stats)
    { grid: { left: 36, right: 12, top: 36, bottom: 28 }, tooltip: { trigger: "axis" }, legend: { top: 0 },
      xAxis: { type: "category", data: data[:labels].map { stats_bucket_label(it, stats) } },
      yAxis: { type: "value", minInterval: 1 },
      series: data[:series].map do |kind, values|
        { type: "bar", stack: "visitors", name: t("admin.stats.show.kinds.#{kind}"), data: values, itemStyle: { color: COLORS[kind] } }
      end }
  end
end
