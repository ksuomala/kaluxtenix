import { Controller } from "@hotwired/stimulus"
import { sendJSON } from "lib/send_json"

export default class extends Controller {
  static targets = ["title", "chooser", "search", "list", "option", "create", "createName", "template", "form", "name", "submit", "error"]
  static values = { url: String }

  open() {
    this.searchTarget.value = ""
    this.filter()
    this.show(this.chooserTarget)
    this.element.showModal()
  }

  close() {
    this.element.close()
  }

  filter() {
    const query = this.searchTarget.value.trim()
    const words = query.split(/\s+/).map(simplify)
    let known = false

    for (const option of this.optionTargets) {
      const name = simplify(option.dataset.name)
      option.parentElement.hidden = !words.every((word) => name.includes(word))
      known ||= name === simplify(query)
    }

    this.createTarget.hidden = !query || known
    this.createNameTarget.textContent = query
  }

  move(event) {
    const stops = [this.searchTarget, ...this.rows]
    const next = stops[stops.indexOf(document.activeElement) + (event.key === "ArrowDown" ? 1 : -1)]
    if (!next) return

    event.preventDefault()
    next.focus()
  }

  confirm(event) {
    event.preventDefault()
    this.rows.length === 1 ? this.rows[0].click() : this.rows[0]?.focus()
  }

  choose({ currentTarget }) {
    this.announce(currentTarget.dataset)
  }

  startCreating() {
    this.formTarget.reset()
    this.formTarget.elements.id.value = crypto.randomUUID()
    this.nameTarget.value = this.searchTarget.value.trim()
    this.showError("")
    this.show(this.formTarget)
    this.nameTarget.focus()
  }

  backToSearch() {
    this.show(this.chooserTarget)
    this.searchTarget.focus()
  }

  async save(event) {
    event.preventDefault()
    this.submitTarget.disabled = true
    this.showError("")

    try {
      const response = await sendJSON("POST", this.urlValue, Object.fromEntries(new FormData(this.formTarget)))
      const body = await response.json().catch(() => null)
      if (response.ok) {
        this.add(body)
        this.announce({ id: body.id, name: body.name, trackingType: body.tracking_type })
      } else {
        this.showError(problem(response, body))
      }
    } catch {
      this.showError("No connection. The exercise is not saved yet, try again.")
    } finally {
      this.submitTarget.disabled = false
    }
  }

  get rows() {
    return [...this.optionTargets, this.createTarget].filter((row) => !row.closest("[hidden]"))
  }

  announce({ id, name, trackingType }) {
    this.close()
    this.dispatch("chosen", { detail: { id, name, trackingType } })
  }

  add({ id, name, tracking_type: trackingType, primary_muscle: muscle }) {
    const item = this.templateTarget.content.firstElementChild.cloneNode(true)
    const option = item.firstElementChild
    Object.assign(option.dataset, { id, name, trackingType })
    option.firstElementChild.textContent = name
    option.lastElementChild.textContent = muscle

    const next = this.optionTargets.find((other) => other.dataset.name.localeCompare(name) > 0)
    this.listTarget.insertBefore(item, next?.parentElement ?? null)
  }

  show(shown) {
    this.chooserTarget.hidden = shown !== this.chooserTarget
    this.formTarget.hidden = shown !== this.formTarget
    this.titleTarget.textContent = shown === this.formTarget ? "New exercise" : "Choose an exercise"
  }

  showError(message) {
    this.errorTarget.textContent = message
    this.errorTarget.hidden = !message
  }
}

function simplify(text) {
  return text.normalize("NFD").toLowerCase().replace(/[^\p{L}\p{N}]/gu, "")
}

function problem(response, body) {
  if (response.status === 401) return "You are signed out. Reload the page to sign in again."
  if (!body?.error?.details) return "The exercise could not be saved. Reload the page and try again."

  return body.error.details.map(({ path, message }) => `${path.replace("_", " ")} ${message}.`).join(" ").replace(/^./, (first) => first.toUpperCase())
}
