import { Controller } from "@hotwired/stimulus"
import { ask } from "lib/ask"

export default class extends Controller {
  static targets = ["input", "problem", "prompt", "saved", "save"]

  connect() {
    this.openedOn = new Date().toDateString()
    this.invalidMessage = this.problemTarget.textContent
    this.show(this.problemTarget.hidden ? "" : this.invalidMessage)
    if (document.activeElement === this.inputTarget) this.select()
  }

  select() {
    this.inputTarget.select()
  }

  type() {
    this.show()
  }

  tidy() {
    if (this.kg) this.inputTarget.value = format(this.kg)
    if (!this.kg && this.inputTarget.value.trim()) this.show(this.invalidMessage)
  }

  check(event) {
    if (this.kg) return

    event.preventDefault()
    this.show(this.invalidMessage)
    this.inputTarget.focus()
  }

  reportOffline(event) {
    event.preventDefault()
    this.show(`No connection. Not ${event.target.id === "delete_weight" ? "deleted" : "saved"} yet, try again.`)
  }

  async confirmDelete(event) {
    if (this.confirmed) return

    event.preventDefault()
    const form = event.target
    const choice = await ask(event.params.question, "", [
      { label: "Delete weight", value: "yes", primary: true },
      { label: "Cancel", value: "", focus: true }
    ])
    if (!choice) return

    this.confirmed = true
    form.requestSubmit()
    this.confirmed = false
  }

  openDay({ target }) {
    if (!target.closest("a")) target.closest("tr").querySelector("a").click()
  }

  // An installed app stays open overnight and would still say "Saved today" in the morning.
  async refreshOnNewDay() {
    if (document.hidden || new Date().toDateString() === this.openedOn) return

    const response = await fetch(location.href, { method: "HEAD" }).catch(() => null)
    if (response?.ok) window.Turbo.visit(location.href, { action: "replace" })
  }

  show(problem = "") {
    const { kg } = this
    const saved = kg !== null && kg === this.savedKg

    this.problemTarget.textContent = problem
    this.problemTarget.hidden = !problem
    this.inputTarget.setAttribute("aria-invalid", Boolean(problem) && !kg)
    this.savedTarget.hidden = !saved || Boolean(problem)
    this.saveTarget.hidden = !kg || saved
    this.saveTarget.textContent = kg ? `Save ${format(kg)} kg` : ""
    this.promptTarget.hidden = Boolean(kg || problem)
  }

  get kg() {
    const text = this.inputTarget.value.trim().replace(",", ".")
    const { min, max } = this.inputTarget.dataset
    if (!/^\d+(\.\d*)?$/.test(text)) return null

    const kg = Math.round(text * 100) / 100
    return kg >= Number(min) && kg <= Number(max) ? kg : null
  }

  get savedKg() {
    return Number(this.inputTarget.dataset.saved)
  }
}

function format(kg) {
  return Number.isInteger(kg) ? `${kg}.0` : String(kg)
}
