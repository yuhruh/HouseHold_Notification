import { Controller } from "@hotwired/stimulus"

// Tips (TipsHelper#page_tips): a bubble pointing at one spot (found by its data-tip), with the rest of
// the page dimmed. A tip marked `auto` shows by itself the first time someone reaches its page, one at
// a time; the ? in the header walks all of the page's tips (1 of 3, Next, Got it). Got it, Next, Escape
// or a tap outside closes it, and it's remembered on the account (TipsController), so it doesn't show
// by itself again on any device. The New sheet's own first-time note closes with dismiss
export default class extends Controller {
  static values = { list: Array, url: String, strings: Object }

  connect() {
    this.onKey = (event) => { if (event.key === "Escape") this.close() }
    this.onMove = () => this.place()
    this.beforeCache = () => this.close()
    document.addEventListener("turbo:before-cache", this.beforeCache)
    // Once the page has settled (fonts, the pinned header), and not over a dialog someone opened
    this.timer = setTimeout(() => this.auto(), 700)
  }

  disconnect() {
    clearTimeout(this.timer)
    document.removeEventListener("turbo:before-cache", this.beforeCache)
    this.close()
  }

  auto() {
    if (document.querySelector("dialog[open]")) return
    const tip = this.listValue.find((tip) => tip.auto && this.spot(tip.key))
    if (tip) this.start([ tip ])
  }

  // The ? in the header: every tip of this page whose spot is on screen
  replay() {
    clearTimeout(this.timer)
    const tips = this.listValue.filter((tip) => this.spot(tip.key))
    if (tips.length) this.start(tips)
  }

  // A first-time note that sits in place (the New sheet's): Got it hides it for good
  dismiss({ params: { key }, target }) {
    this.seen(key)
    target.closest("[data-tip-note]")?.remove()
  }

  start(tips) {
    this.close()
    this.tips = tips
    this.index = 0
    document.addEventListener("keydown", this.onKey)
    window.addEventListener("resize", this.onMove)
    window.addEventListener("scroll", this.onMove, { passive: true })
    this.render()
  }

  next() {
    this.seen(this.tip.key)
    if (this.index + 1 < this.tips.length) {
      this.index += 1
      this.render()
    } else {
      this.close()
    }
  }

  close() {
    if (!this.tips) return
    this.seen(this.tip.key)
    this.layer?.remove()
    this.tips = this.layer = null
    document.removeEventListener("keydown", this.onKey)
    window.removeEventListener("resize", this.onMove)
    window.removeEventListener("scroll", this.onMove)
  }

  get tip() {
    return this.tips[this.index]
  }

  render() {
    this.layer?.remove()
    const { title, body } = this.tip
    const last = this.index + 1 === this.tips.length
    const el = this.spot(this.tip.key)
    if (!el) return this.close()
    if (!el.closest("header, #tab-bar")) el.scrollIntoView({ block: "center" })

    this.layer = document.createElement("div")
    this.layer.innerHTML = `
      <div class="fixed inset-0 z-[70]" data-tip-shade></div>
      <div class="pointer-events-none fixed z-[71] rounded-2xl border-4 border-amber-400 shadow-[0_0_0_200vmax_rgb(15_23_42/0.45)]" data-tip-ring></div>
      <div role="dialog" aria-modal="true" aria-labelledby="tip_title" class="fixed z-[72] w-64 max-w-[calc(100vw-1.25rem)] rounded-2xl border-2 border-gray-900 bg-white p-3 text-gray-900 shadow-[3px_3px_0_var(--color-gray-900)]" data-tip-bubble>
        <span class="absolute h-3.5 w-3.5 rotate-45 border-gray-900 bg-white" data-tip-arrow></span>
        <p id="tip_title" class="font-bold"></p>
        <p class="mt-0.5 text-sm text-gray-800" data-tip-body></p>
        <div class="mt-2 flex items-center justify-between gap-2">
          <span class="text-xs text-gray-600" data-tip-step></span>
          <button type="button" class="btn-press press-sm cursor-pointer rounded-xl bg-blue-200 px-3 py-1 text-sm font-bold text-gray-900" data-tip-next></button>
        </div>
      </div>`
    this.layer.querySelector("#tip_title").textContent = title
    this.layer.querySelector("[data-tip-body]").textContent = body
    this.layer.querySelector("[data-tip-step]").textContent = this.tips.length > 1
      ? this.stringsValue.step.replace("%{n}", this.index + 1).replace("%{total}", this.tips.length) : ""
    const button = this.layer.querySelector("[data-tip-next]")
    button.textContent = last ? this.stringsValue.got_it : this.stringsValue.next
    button.addEventListener("click", () => this.next())
    this.layer.querySelector("[data-tip-shade]").addEventListener("click", () => this.close())
    document.body.append(this.layer)
    this.place()
    button.focus({ preventScroll: true })
  }

  // The ring hugs the spot; the bubble sits above it in the lower half of the screen, else under it,
  // kept on screen, its arrow pointing at the spot's middle
  place() {
    if (!this.layer) return
    const el = this.spot(this.tip.key)
    if (!el) return this.close()
    const box = el.getBoundingClientRect()
    const ring = this.layer.querySelector("[data-tip-ring]")
    const bubble = this.layer.querySelector("[data-tip-bubble]")
    const arrow = this.layer.querySelector("[data-tip-arrow]")
    Object.assign(ring.style, { left: `${box.left - 6}px`, top: `${box.top - 6}px`, width: `${box.width + 12}px`, height: `${box.height + 12}px` })

    const width = bubble.offsetWidth
    const middle = box.left + box.width / 2
    const left = Math.min(Math.max(middle - width / 2, 10), window.innerWidth - width - 10)
    const above = box.top + box.height / 2 > window.innerHeight / 2
    Object.assign(bubble.style, above
      ? { left: `${left}px`, top: "auto", bottom: `${window.innerHeight - box.top + 18}px` }
      : { left: `${left}px`, top: `${box.bottom + 18}px`, bottom: "auto" })
    const x = Math.min(Math.max(middle - left - 7, 14), width - 28)
    Object.assign(arrow.style, above
      ? { left: `${x}px`, top: "auto", bottom: "-9px", borderWidth: "0 2px 2px 0" }
      : { left: `${x}px`, top: "-9px", bottom: "auto", borderWidth: "2px 0 0 2px" })
  }

  // The first spot for this tip that's on screen (the tab bar's New on a phone, the header's on a computer)
  spot(key) {
    return [ ...document.querySelectorAll(`[data-tip="${key}"]`) ]
      .find((el) => el.checkVisibility ? el.checkVisibility() : el.getClientRects().length > 0)
  }

  seen(key) {
    const tip = this.listValue.find((tip) => tip.key === key)
    if (tip) tip.auto = false
    this.done ||= new Set()
    if (this.done.has(key)) return
    this.done.add(key)
    const token = document.querySelector("meta[name=csrf-token]")?.content
    fetch(this.urlValue.replace("KEY", encodeURIComponent(key)), { method: "PATCH", headers: { "X-CSRF-Token": token }, keepalive: true }).catch(() => {})
  }
}
