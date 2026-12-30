import { TIMEOUT, meta, sendJSON } from "lib/send_json"
import { store } from "lib/store"

const FIRST_DELAY = 2_000
const LONGEST_DELAY = 60_000
const MOST_CONFLICTS = 5

// Changes wait in localStorage until the server has confirmed them, so every request must be safe to repeat.
class Outbox extends EventTarget {
  #rejections = new Map()
  #failed = new Set()
  #delay = FIRST_DELAY
  #retry = null
  #sending = false
  #renewedToken = false
  #conflicts = 0

  owner = ""
  // null, "offline", "failing" or "signed out"
  trouble = null

  constructor() {
    super()
    addEventListener("online", () => this.flush())
    addEventListener("storage", (event) => this.#noticeOtherTab(event))
    addEventListener("beforeunload", (event) => this.survivesReload || event.preventDefault())
    document.addEventListener("visibilitychange", () => document.visibilityState === "visible" && this.flush())
    document.addEventListener("turbo:load", () => this.#resume())
    // The first page has often finished loading by now.
    this.#resume()
  }

  open() {
    this.owner = meta("user")
    this.trouble = null
    this.#rejections.clear()
    this.#failed.clear()
  }

  put(path, method, body) {
    const { entries } = this
    const pending = entries.find((entry) => entry.path === path)
    // The clock may have gone back since the others were added.
    const at = pending?.at ?? Math.max(Date.now(), ...entries.map((entry) => entry.at + 1))

    store.set(this.#keyOf(path), JSON.stringify({ at, method, body: pending?.method === method ? merge(pending.body, body) : body }))
    this.flush()
  }

  drop(path) {
    store.remove(this.#keyOf(path))
  }

  // Also what is under the path, as the sets of a workout.
  forget(path) {
    this.entries.filter((entry) => entry.path.startsWith(path)).forEach((entry) => this.drop(entry.path))
    this.#changed()
  }

  get entries() {
    if (!this.owner) return []

    const prefix = this.#keyOf("")
    return store.keys(prefix)
      .map((key) => ({ path: key.slice(prefix.length), raw: store.get(key) }))
      .map((entry) => ({ ...entry, ...parse(entry.raw) }))
      .filter((entry) => entry.method)
      .sort((one, other) => one.at - other.at)
  }

  get waiting() {
    return this.entries.filter((entry) => !this.problem(entry.path))
  }

  get survivesReload() {
    return this.entries.every((entry) => store.survivesReload(this.#keyOf(entry.path)))
  }

  problem(path) {
    const rejection = this.#rejections.get(path)
    return rejection?.raw === store.get(this.#keyOf(path)) ? rejection : undefined
  }

  flush() {
    this.#delay = FIRST_DELAY
    return this.#sendAll()
  }

  // The latest version the server gave of a workout, or of an exercise's note.
  versionOf(path) {
    const { resource, version } = parse(store.get(`version:${this.owner}`)) ?? {}
    return resource === resourceOf(path) ? version : undefined
  }

  learnVersion(path, version) {
    store.set(`version:${this.owner}`, JSON.stringify({ resource: resourceOf(path), version }))
  }

  // For a change that is not to be made later. Resolves to the response, or null without a connection.
  async sendNow(method, path) {
    for (let tries = 0; tries < MOST_CONFLICTS; tries++) {
      const response = await this.#request(method, path).catch(() => null)
      if (response?.status !== 409) return response
    }
    return null
  }

  async #sendAll() {
    clearTimeout(this.#retry)
    if (this.#sending) return

    const { owner } = this
    this.#sending = true
    this.#changed()
    for (let entry; (entry = this.#next()) && await this.#send(entry);) this.#changed()
    this.#sending = false
    this.#changed()
    if (owner !== this.owner) this.flush()
  }

  // One that keeps failing goes last, so that it does not hold up the others.
  #next() {
    const { waiting } = this
    if (waiting.every(({ path }) => this.#failed.has(path))) this.#failed.clear()
    return waiting.find(({ path }) => !this.#failed.has(path))
  }

  async #send({ path, raw, method, body }) {
    const { owner } = this
    const known = this.versionOf(path)
    let response
    try {
      response = await this.#request(method, path, body)
    } catch {
      return this.#wait("offline")
    }
    if (owner !== this.owner) return true
    if (response.status === 401) return this.#stop("signed out")
    if (response.status === 409) return this.#resend(known)
    if (response.status >= 500 || [408, 429].includes(response.status)) {
      this.#failed.add(path)
      return this.#wait("failing")
    }

    if (!response.ok) {
      const { details } = (await response.json().catch(() => null))?.error ?? {}
      if (response.status === 422 && !details && !this.#renewedToken) return this.#renewToken()

      this.#rejections.set(path, { raw, gone: response.status === 404, message: reason(response.status, details) })
    } else if (store.get(this.#keyOf(path)) === raw) {
      store.remove(this.#keyOf(path))
    }
    this.trouble = null
    this.#failed.delete(path)
    this.#renewedToken = false
    this.#conflicts = 0
    return true
  }

  async #request(method, path, body) {
    const { owner } = this
    const response = await sendJSON(method, path, body, { "X-User": owner, "X-Version": this.versionOf(path) ?? "" })
    const version = response.headers.get("X-Version")
    if (version && owner === this.owner) this.learnVersion(path, version)
    return response
  }

  // Another device made a change since, or an earlier request that seemed lost did arrive. What waits here is newer.
  #resend(known) {
    if (known) this.dispatchEvent(new Event("conflict"))
    this.#conflicts += 1
    return this.#conflicts < MOST_CONFLICTS || this.#wait("failing")
  }

  // The token ends with the browser's session, while the sign-in lasts.
  async #renewToken() {
    try {
      const page = await (await fetch(location.href, { signal: AbortSignal.timeout(TIMEOUT) })).text()
      const { content } = new DOMParser().parseFromString(page, "text/html").querySelector("meta[name=csrf-token]")
      document.querySelector("meta[name=csrf-token]").content = content
      this.#renewedToken = true
      return true
    } catch {
      return this.#wait("offline")
    }
  }

  #wait(trouble) {
    this.#retry = setTimeout(() => this.#sendAll(), this.#delay)
    this.#delay = Math.min(this.#delay * 2, LONGEST_DELAY)
    return this.#stop(trouble)
  }

  #stop(trouble) {
    this.trouble = trouble
    return false
  }

  #resume() {
    if (this.owner !== meta("user")) this.open()
    this.flush()
  }

  #noticeOtherTab({ key, newValue }) {
    if (!this.owner || !key?.startsWith(this.#keyOf(""))) return

    if (newValue) this.dispatchEvent(new Event("arrival"))
    this.#changed()
  }

  #keyOf(path) {
    return `outbox:${this.owner}:${path}`
  }

  #changed() {
    this.dispatchEvent(new Event("change"))
  }
}

const NAMES = { load_kg: "kg", rpe: "RPE" }

function reason(status, details) {
  if (status === 404) return "Not saved: this workout has been deleted."
  if (!details) return "This could not be saved. Reload the page and try again."

  return `Not saved: ${details.map(({ path, message }) => `${NAMES[path] ?? path.replaceAll("_", " ")} ${message}`.trim()).join(", ")}.`
}

function merge(earlier, later) {
  if (!later?.changed) return later && { ...earlier, ...later, changed: undefined }

  const changed = earlier.changed && [...new Set([...earlier.changed, ...later.changed])]
  return { ...later, set: { ...earlier.set, ...changesIn(later) }, changed }
}

function parse(raw) {
  try {
    return JSON.parse(raw)
  } catch {
    return null
  }
}

function resourceOf(path) {
  return path.split("/").slice(0, 3).join("/")
}

export function changesIn({ set, changed }) {
  return changed ? Object.fromEntries(changed.map((field) => [field, set[field]])) : set
}

export const outbox = new Outbox()
