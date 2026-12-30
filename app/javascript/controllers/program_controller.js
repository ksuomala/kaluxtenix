import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"
import { ask } from "lib/ask"

export default class extends Controller {
  static targets = ["week", "weekButton", "editor", "saved"]

  showWeek({ params: { week } }) {
    for (const row of this.weekTargets) row.classList.toggle("calendar-shown", row.dataset.week === `${week}`)
    for (const button of this.weekButtonTargets) button.setAttribute("aria-pressed", button.dataset.programWeekParam === `${week}`)
  }

  reveal() {
    this.revealing = true
  }

  rememberSaved() {
    this.justSaved = true
  }

  loaded() {
    if (this.hasSavedTarget) this.savedTarget.hidden = !this.justSaved
    if (!this.editorTarget.contains(document.activeElement)) this.editorTarget.focus({ preventScroll: true })
    if (this.revealing) this.scrollToEditor()
    this.justSaved = this.revealing = false
  }

  scrollToEditor() {
    const { top } = this.editorTarget.getBoundingClientRect()
    if (top >= 0 && top < innerHeight / 2) return

    this.editorTarget.scrollIntoView({ block: "start", behavior: scrolling() })
  }

  showCalendar() {
    const [workout] = this.element.querySelectorAll(".calendar-shown [aria-current], .calendar-elsewhere [aria-current]")
    scrollTo({ top: 0, behavior: scrolling() })
    workout?.focus({ preventScroll: true })
  }

  // A missing frame means another page came back, such as the sign-in page.
  leaveFrame(event) {
    event.preventDefault()
    event.detail.visit(event.detail.response)
  }

  sayOffline(event) {
    // Turbo also fetches a link that the pointer only passes over.
    if (event.target instanceof HTMLAnchorElement) return

    event.preventDefault()
    Turbo.navigator.currentVisit?.fail()
    ask("No connection", "Try again in a moment.", [{ label: "OK", value: "", primary: true, focus: true }])
  }

  async confirm(event) {
    const form = event.target
    if (form === this.confirmed) return

    event.preventDefault()
    const { title, text, button } = event.params
    const choice = await ask(title, text, [{ label: button, value: "yes", primary: true }, { label: "Cancel", value: "", focus: true }])
    if (choice) this.submit(form)
  }

  async copy(event) {
    this.reveal()
    const form = event.target
    const { week, day, replace } = form.elements
    const there = event.params.occupied[`${week.value}-${day.value}`]
    if (form === this.confirmed || !there) return

    event.preventDefault()
    const choice = await ask(`${week.value === "later" ? "Those days already have" : "That day already has"} ${there}`, "", [
      { label: `Replace ${there}`, value: "true", primary: true },
      { label: "Keep both", value: "false" },
      { label: "Cancel", value: "" }
    ])
    if (!choice) return

    replace.value = choice
    this.submit(form)
  }

  submit(form) {
    this.confirmed = form
    form.requestSubmit()
    this.confirmed = null
  }
}

function scrolling() {
  return matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth"
}
