import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"
import { outbox } from "lib/outbox"

export default class extends Controller {
  static targets = ["offline", "unsaved", "link"]

  connect() {
    this.onChange = () => this.render()
    outbox.addEventListener("change", this.onChange)
    outbox.open()
    outbox.flush()
  }

  disconnect() {
    outbox.removeEventListener("change", this.onChange)
  }

  render() {
    // Their workout has been deleted, so they can never be saved.
    outbox.entries.filter((entry) => outbox.problem(entry.path)?.gone).forEach((entry) => outbox.drop(entry.path))

    const stuck = outbox.entries.filter((entry) => outbox.trouble || outbox.problem(entry.path))
    const [workoutPath] = stuck.map((entry) => entry.path.match(/^\/workouts\/[^/]+/)?.[0]).filter(Boolean)

    this.unsavedTarget.hidden = !workoutPath
    if (workoutPath) this.linkTarget.href = workoutPath
  }

  showOffline(event) {
    event.preventDefault()
    Turbo.navigator.currentVisit?.fail()
    this.offlineTarget.hidden = false
  }
}
