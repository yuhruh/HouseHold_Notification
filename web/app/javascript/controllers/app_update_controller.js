import { Controller } from "@hotwired/stimulus"

// Keeps an open app on the latest version (About This App). On load, every time the app comes back to
// the screen (also from the back/forward cache, or back online) and every 5 minutes while it's on
// screen, it asks /version for the server's build. When that differs from the build this page was
// rendered with, it never reloads in your face as the app opens (that was a 2-3 s wait, and the tap
// you'd just made was lost): the next page you go to loads in full, with the new version, instead of
// through Turbo; if you leave the app first, the page reloads while you're away; and once nothing has
// been touched for 20 s it reloads in place, where you were. Check For Updates reloads at once, and
// tells your other devices: a page of yours rendered before that press updates at once on its next
// check ("Updating to …" bar, then a reload) instead of waiting. Never while a form on the page has
// been changed: then it offers Update Now. After an update it shows a card with
// what's new since the version this device last saw, and marks About This App New (menu row, a dot
// on your photo, the versions on the page) until you open it. Turbo also reloads on navigation,
// because the app-build meta tag is tracked.
const SEEN = "app-update-seen"
const UNREAD = "app-update-unread"
const SCROLL = "app-update-scroll"
const CHECK_EVERY = 5 * 60 * 1000
const MIN_GAP = 10 * 1000
const QUIET = 20 * 1000
let lastCheck = 0

const read = (key) => { try { return JSON.parse(localStorage.getItem(key)) } catch (_) { return null } }
const write = (key, value) => { try { localStorage.setItem(key, JSON.stringify(value)) } catch (_) {} }
const readSeen = () => read(SEEN)
const writeSeen = (seen) => write(SEEN, seen)
const readUnread = () => (Array.isArray(read(UNREAD)) ? read(UNREAD) : [])
const addUnread = (entries) => write(UNREAD, [...new Set([...readUnread(), ...entries.map((entry) => entry.version)])])

export default class extends Controller {
  static targets = ["toast", "title", "notes", "reload", "status", "card", "cardTitle", "cardNote", "newBadge", "about", "bar"]
  static values = { url: String, everywhereUrl: String, version: String, build: String, rendered: Number, strings: Object }

  newBadgeTargetConnected(badge) {
    badge.hidden = readUnread().length === 0
  }

  // About This App: tag the versions that are new to this device, then they're read; and check now
  aboutTargetConnected(page) {
    this.tagNew(readUnread())
    write(UNREAD, [])
    this.newBadgeTargets.forEach((badge) => { badge.hidden = true })
    this.checkNow()
  }

  // The versions' New tag on About This App
  tagNew(versions) {
    this.aboutTarget.querySelectorAll("[data-version]").forEach((entry) => {
      if (versions.includes(entry.dataset.version)) entry.querySelector("[data-new-tag]").hidden = false
    })
  }

  closeCard() {
    this.cardTarget.hidden = true
  }

  connect() {
    this.showWhatsNew()
    this.restoreScroll()
    this.touchedAt = Date.now()
    this.onVisible = () => {
      if (document.visibilityState === "visible") this.check({ back: true })
      else if (this.waiting && !this.leaving && !this.editing()) this.reloadHere()
    }
    // Back on screen without a visibility change: restored from the back/forward cache, or back online
    this.onShow = (event) => { if (event.persisted) this.check({ back: true }) }
    this.onOnline = () => this.check({ back: true })
    this.onTouch = () => { this.touchedAt = Date.now() }
    // Going to another page also makes this one "hidden": that's not leaving the app, and a reload then
    // would cancel the page you tapped
    this.onLeave = () => { this.leaving = true }
    // A newer build is waiting: the page you go to next loads in full (the tap itself loads it, no
    // second fetch) instead of through Turbo
    this.onVisit = (event) => {
      if (!this.waiting) return
      event.preventDefault()
      this.leaving = true
      window.location.assign(event.detail.url)
    }
    document.addEventListener("visibilitychange", this.onVisible)
    document.addEventListener("turbo:before-visit", this.onVisit)
    window.addEventListener("beforeunload", this.onLeave)
    window.addEventListener("pageshow", this.onShow)
    window.addEventListener("online", this.onOnline)
    for (const type of ["pointerdown", "keydown", "wheel", "touchstart"]) window.addEventListener(type, this.onTouch, { passive: true })
    this.timer = setInterval(() => {
      if (document.visibilityState === "visible") this.check()
    }, CHECK_EVERY)
    // A newer build is waiting: reload in place once the page has been left alone for a while
    this.quietTimer = setInterval(() => {
      if (this.waiting && document.visibilityState === "visible" && Date.now() - this.touchedAt >= QUIET && !this.editing()) this.reloadHere()
    }, 5000)
    this.check()
  }

  disconnect() {
    document.removeEventListener("visibilitychange", this.onVisible)
    document.removeEventListener("turbo:before-visit", this.onVisit)
    window.removeEventListener("beforeunload", this.onLeave)
    window.removeEventListener("pageshow", this.onShow)
    window.removeEventListener("online", this.onOnline)
    for (const type of ["pointerdown", "keydown", "wheel", "touchstart"]) window.removeEventListener(type, this.onTouch)
    clearInterval(this.timer)
    clearInterval(this.quietTimer)
  }

  // About This App → Check For Updates (also run when the page opens, without the press). The press
  // tells your other devices to follow, whether this one was behind or already on the latest
  async checkNow(event) {
    this.setStatus(this.stringsValue.checking)
    const updated = await this.check({ force: true, press: !!event })
    if (updated === null) this.setStatus(this.stringsValue.failed)
    else if (!updated) this.setStatus(this.stringsValue.latest)
    else this.setStatus(this.pending ? this.stringsValue.ready : this.stringsValue.updating)
  }

  // true when a newer build was found (the page reloads or asks), false when this is the latest,
  // null when the server couldn't be reached
  // back: the app just came back to the screen, so check whatever the last check was
  async check({ force = false, back = false, press = false } = {}) {
    if (!force && !back && Date.now() - lastCheck < MIN_GAP) return false
    lastCheck = Date.now()
    let data
    try {
      const response = await fetch(`${this.urlValue}?since=${encodeURIComponent(this.versionValue)}`, { cache: "no-store", headers: { Accept: "application/json" } })
      if (!response.ok) return null
      data = await response.json()
    } catch (_) {
      return null
    }
    if (press) await this.tellOtherDevices()
    if (data.build === this.buildValue) return false

    // You pressed Check For Updates on another device after this page was rendered: update now
    const asked = !force && data.everywhere_at > this.renderedValue
    if (!force && !asked) {
      // Not now: on the next page you go to, or while you're away (onVisit, onVisible)
      navigator.serviceWorker?.getRegistration().then((registration) => registration?.update()).catch(() => {})
      this.waiting = data
      return true
    }
    try { await (await navigator.serviceWorker?.getRegistration())?.update() } catch (_) {}
    if (this.editing()) {
      this.pending = data
      this.showToast(this.stringsValue.ready, data.notes, true)
    } else {
      if (asked && this.hasBarTarget) {
        this.barTarget.textContent = this.stringsValue.updating_to.replace("%{version}", data.version)
        this.barTarget.hidden = false
      }
      this.reloadHere()
    }
    return true
  }

  // Check For Updates was pressed: the server notes it, so your other devices follow on their next check
  async tellOtherDevices() {
    if (!this.hasEverywhereUrlValue || !this.everywhereUrlValue) return
    const token = document.querySelector("meta[name=csrf-token]")?.content
    try {
      await fetch(this.everywhereUrlValue, { method: "POST", keepalive: true, headers: { "X-CSRF-Token": token, Accept: "application/json" } })
    } catch (_) {}
  }

  // Reload where you were: same address (the Spending day is in it), same scroll
  reloadHere() {
    try { sessionStorage.setItem(SCROLL, JSON.stringify({ href: location.href, y: window.scrollY })) } catch (_) {}
    window.location.reload()
  }

  restoreScroll() {
    let saved
    try {
      saved = JSON.parse(sessionStorage.getItem(SCROLL))
      sessionStorage.removeItem(SCROLL)
    } catch (_) { return }
    if (saved?.href === location.href && saved.y > 0) requestAnimationFrame(() => window.scrollTo(0, saved.y))
  }

  reload() {
    if (this.pending) {
      writeSeen({ version: this.pending.version, build: this.pending.build })
      addUnread(this.pending.notes)
    }
    window.location.reload()
  }

  dismiss() {
    this.toastTarget.hidden = true
  }

  async showWhatsNew() {
    const seen = readSeen()
    writeSeen({ version: this.versionValue, build: this.buildValue })
    if (!seen || seen.build === this.buildValue) return
    try {
      const response = await fetch(`${this.urlValue}?since=${encodeURIComponent(seen.version)}`, { cache: "no-store", headers: { Accept: "application/json" } })
      const data = await response.json()
      if (!data.notes.length) return
      // Updated while on About This App: the page itself shows what's new
      if (this.hasAboutTarget) return this.tagNew(data.notes.map((entry) => entry.version))
      addUnread(data.notes)
      this.newBadgeTargets.forEach((badge) => { badge.hidden = false })
      if (this.hasCardTarget) this.showCard(data)
      else this.showToast(this.stringsValue.updated.replace("%{version}", data.version), data.notes, false)
    } catch (_) {}
  }

  // Signed in: the newest change in a card at the top of the page; See What's New lists them all
  showCard(data) {
    this.cardTitleTarget.textContent = this.stringsValue.updated_short.replace("%{version}", data.version)
    this.cardNoteTarget.textContent = data.notes[0].notes[0] ?? ""
    this.cardTarget.hidden = false
  }

  showToast(title, entries, offerReload) {
    if (!this.hasToastTarget) return
    this.titleTarget.textContent = title
    this.notesTarget.replaceChildren(...entries.flatMap((entry) => entry.notes).map((note) => {
      const item = document.createElement("li")
      item.textContent = note
      return item
    }))
    this.reloadTarget.hidden = !offerReload
    this.toastTarget.hidden = false
  }

  setStatus(text) {
    if (this.hasStatusTarget) this.statusTarget.textContent = text
  }

  // A field changed from what the page loaded with, so a reload would lose it
  editing() {
    return [...document.querySelectorAll("input, textarea, select")].some((field) => {
      if (field.closest("[data-app-update-ignore]")) return false
      if (field.type === "checkbox" || field.type === "radio") return field.checked !== field.defaultChecked
      if (field.tagName === "SELECT") {
        const options = [...field.options]
        if (field.multiple) return options.some((option) => option.selected !== option.defaultSelected)
        const initial = options.findIndex((option) => option.defaultSelected)
        return field.selectedIndex !== Math.max(initial, 0)
      }
      if (["hidden", "submit", "button", "file"].includes(field.type)) return field.type === "file" && field.files.length > 0
      return field.value !== field.defaultValue
    })
  }
}
