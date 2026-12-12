import { Controller } from "@hotwired/stimulus"
import * as echarts from "echarts"

// Renders one dashboard chart (PRD §8) and drills down on click: points carry `filters` (loaded
// into the drill-down Turbo Frame) or a `record_id` (box plot outliers open the record).
export default class extends Controller {
  static values = { option: Object, drillUrl: String, recordUrl: String, frame: String }

  connect() {
    // Dark mode (header theme menu) uses ECharts' dark theme on the page's own background
    const theme = document.documentElement.dataset.theme
    const dark = theme === "dark" || (theme === "system" && window.matchMedia("(prefers-color-scheme: dark)").matches)
    this.chart = echarts.init(this.element, dark ? "dark" : null, { renderer: "canvas" })
    const option = this.withNotes(this.optionValue)
    this.chart.setOption(dark ? { backgroundColor: "transparent", ...option } : option)
    this.fitLabels()
    this.chart.on("click", (params) => this.drill(params))
    this.resize = () => { this.fitLabels(); this.chart.resize() }
    window.addEventListener("resize", this.resize)
  }

  // Rotated x-axis labels (billing cycles, categories) get smaller and steeper on screens under 500px
  fitLabels() {
    const label = this.optionValue.xAxis?.axisLabel
    if (!label?.rotate) return
    const narrow = window.innerWidth < 500
    this.chart.setOption({ xAxis: { axisLabel: narrow ? { fontSize: 9, rotate: 50 } : { fontSize: 12, rotate: label.rotate } } })
  }

  // Points may carry a `note` (a utility bill's card discount): the axis tooltip adds it under the value
  withNotes(option) {
    if (!option.series?.some((s) => s.data?.some((d) => d?.note))) return option
    const escape = (text) => String(text).replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`)
    const formatter = (items) => {
      const list = Array.isArray(items) ? items : [items]
      const lines = list.map((item) => {
        const value = Array.isArray(item.value) ? item.value[1] : item.value
        const note = item.data?.note ? `<br><span style="padding-left:14px;color:#1e40af">${escape(item.data.note)}</span>` : ""
        return `${item.marker}${escape(item.seriesName)}: <b>${Number(value).toLocaleString()}</b>${note}`
      })
      return [escape(list[0]?.axisValueLabel ?? list[0]?.name ?? ""), ...lines].join("<br>")
    }
    return { ...option, tooltip: { ...option.tooltip, formatter } }
  }

  disconnect() {
    window.removeEventListener("resize", this.resize)
    this.chart?.dispose()
  }

  drill(params) {
    const data = params.data || {}
    // A point may carry its own address (Vehicles: a month's bar opens that vehicle's month)
    if (data.url) {
      window.Turbo.visit(data.url)
      return
    }
    if (data.record_id) {
      window.Turbo.visit(this.recordUrlValue.replace("RECORD_ID", data.record_id))
      return
    }
    if (!data.filters) return
    const frame = document.getElementById(this.frameValue)
    frame.src = `${this.drillUrlValue}?${new URLSearchParams(data.filters)}`
    frame.scrollIntoView({ behavior: "smooth", block: "nearest" })
  }
}
