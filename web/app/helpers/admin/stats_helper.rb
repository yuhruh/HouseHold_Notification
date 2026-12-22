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

  def stats_bar_option(counts, stats)
    { grid: { left: 36, right: 12, top: 16, bottom: 28 }, tooltip: { trigger: "axis" },
      xAxis: { type: "category", data: counts.keys.map { stats_bucket_label(it, stats) } },
      yAxis: { type: "value", minInterval: 1 },
      series: [ { type: "bar", name: t("admin.stats.show.tiles.households"), data: counts.values, itemStyle: { color: COLORS["bars"], borderRadius: [ 4, 4, 0, 0 ] } } ] }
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
