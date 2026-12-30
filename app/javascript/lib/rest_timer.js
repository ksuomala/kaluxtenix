import { store } from "lib/store"

// Only the end time is kept, so the rest is still right after a reload or a locked phone.
export class RestTimer {
  constructor(workoutId) {
    this.key = `rest:${workoutId}`
  }

  get rest() {
    return JSON.parse(store.get(this.key))
  }

  set rest(rest) {
    rest ? store.set(this.key, JSON.stringify(rest)) : store.remove(this.key)
  }

  get secondsLeft() {
    const { rest } = this
    if (!rest) return 0

    const seconds = Math.ceil((rest.endsAt - Date.now()) / 1000)
    // More than the whole rest means that the clock went back.
    if (seconds > rest.total) this.start(rest.total)
    return Math.min(seconds, rest.total)
  }

  start(seconds) {
    this.rest = seconds > 0 ? { endsAt: Date.now() + seconds * 1000, total: seconds } : null
  }

  shift(seconds) {
    const { endsAt, total } = this.rest
    this.rest = { endsAt: endsAt + seconds * 1000, total: Math.max(total + seconds, 15) }
  }

  clear() {
    this.rest = null
  }
}
