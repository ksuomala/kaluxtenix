import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"
import { clock, count, loadValue, parseNumber, plainNumber } from "lib/format"
import { outbox } from "lib/outbox"
import { RestTimer } from "lib/rest_timer"
import { sendJSON } from "lib/send_json"
import { WorkoutState } from "lib/workout_state"

const DEFAULT_REST = 120
const DOUBLE_TAP = 400
const FINGER = 24

export default class extends Controller {
  static outlets = ["exercise-picker"]
  static targets = [
    "progress", "running", "elapsed", "finished", "duration", "columns", "blocks", "block", "set", "empty", "add", "notes", "finish",
    "status", "statusText", "signIn", "timer", "restLine", "rest", "restLeft", "restTotal", "next", "nextText", "restOver",
    "startRest", "allDone", "reopen", "setMenu", "exerciseMenu", "confirm", "setOptions", "exerciseOptions", "blockTemplate"
  ]
  static values = { url: String, workout: Object }

  connect() {
    this.workout = new WorkoutState(this.workoutValue)
    this.timer = new RestTimer(this.workout.id)
    this.listeners = { change: () => this.renderSaving(), arrival: () => this.catchUp(), conflict: () => (this.behind = true) }
    for (const [name, listener] of Object.entries(this.listeners)) outbox.addEventListener(name, listener)
    outbox.open()
    this.catchUp()

    // A change can be confirmed after the server rendered this page and before the browser showed it.
    outbox.versionOf(this.urlValue) > this.workout.version ? this.refresh() : outbox.learnVersion(this.urlValue, this.workout.version)
    this.ticking = setInterval(() => this.tick(), 250)
    outbox.flush()
  }

  disconnect() {
    clearInterval(this.ticking)
    for (const [name, listener] of Object.entries(this.listeners)) outbox.removeEventListener(name, listener)
  }

  catchUp() {
    this.replay()
    if (!this.current || this.current.completed_at) this.current = this.workout.nextToDo
    this.closeOutdatedMenus()
    this.layOut()
    this.render()
  }

  async refresh() {
    const response = await sendJSON("GET", this.urlValue).catch(() => null)
    if (!response?.ok) return

    const latest = await response.json().catch(() => null)
    if (!latest) return
    // Something was saved in the meantime, and is no longer in the outbox either.
    if (latest.version < outbox.versionOf(this.urlValue)) return void (this.behind = true)

    outbox.learnVersion(this.urlValue, latest.version)
    this.workout.update(latest)
    this.catchUp()
  }

  visibilityChanged() {
    document.visibilityState === "hidden" ? this.commitFocused() : this.refresh()
  }

  restored({ persisted }) {
    if (persisted) this.refresh()
  }

  replay() {
    for (const entry of outbox.entries) {
      const [, exerciseId] = entry.path.match(/^\/exercises\/(.+)$/) ?? []
      const [, setId] = entry.path.startsWith(`${this.urlValue}/`) ? entry.path.match(/\/sets\/(.+)$/) : []

      if (exerciseId) {
        this.workout.replay({ ...entry, kind: "exercise", id: exerciseId })
      } else if (setId) {
        if (entry.method === "DELETE" || this.knows(entry.body.set.exercise_id)) this.workout.replay({ ...entry, kind: "set", id: setId })
      } else if (entry.path === this.urlValue) {
        this.workout.replay({ ...entry, kind: "workout" })
      }
    }
  }

  selectText({ target }) {
    if (target.matches("input")) target.select()
  }

  noticeTyping({ target }) {
    this.typed = target
    target.style.setProperty("--length", target.value.length)
  }

  advance(event) {
    const { target } = event
    if (!target.matches("input")) return

    event.preventDefault()
    const inputs = [...target.closest("[data-id]").querySelectorAll("input")]
    const next = inputs[inputs.indexOf(target) + 1]
    if (next) return next.focus()

    const set = this.setOf(target)
    target.blur()
    if (!set.completed_at && !this.finishSet(set)) return
    // A phone would open its keyboard over the rest timer.
    if (this.current && matchMedia("(hover: hover) and (pointer: fine)").matches) this.inputOf(this.current, "load_kg").focus({ preventScroll: true })
  }

  // A field that was only visited can show an older value than the workout has by now.
  commit({ target }) {
    if (target !== this.typed) return

    this.typed = null
    if (target.matches("textarea")) {
      this.commitNotes(target)
    } else if (target.matches("input")) {
      this.commitNumber(target)
    }
  }

  commitFocused() {
    if (this.typed) this.commit({ target: this.typed })
  }

  commitNumber(input) {
    const set = this.setOf(input)
    if (!set) return

    const field = input.name
    const typed = parseNumber(input.value, { decimals: field === "rpe" ? 1 : 2, bodyweight: !this.workout.isWeighted(set) })
    const cleared = typed === null && field !== "rpe" && set.completed_at

    if (!cleared && input.value !== this.text(set, field) && typed !== set[field]) {
      set[field] = typed
      this.hint = null
      this.save(set, field)
    }
    input.value = this.text(set, field)
    this.render()
  }

  commitNotes({ name, value, dataset }) {
    const notes = value.trim() || null

    if (name === "workout_notes" && notes !== this.workout.notes) {
      this.workout.notes = notes
      outbox.put(this.urlValue, "PATCH", { notes })
    } else if (name === "exercise_notes" && notes !== this.workout.exercises[dataset.exerciseId].notes) {
      this.workout.exercises[dataset.exerciseId].notes = notes
      outbox.put(`/exercises/${dataset.exerciseId}`, "PATCH", { notes })
      this.render()
    }
  }

  select({ currentTarget }) {
    this.current = this.setOf(currentTarget)
    this.render()
    this.reveal()
  }

  // What a tap moves or opens under the finger must not get the second tap of a double tap.
  ignoreDoubleTap(event) {
    const { clientX: x, clientY: y, timeStamp: at } = event
    if (at - this.moved?.at < DOUBLE_TAP && Math.hypot(x - this.moved.x, y - this.moved.y) < FINGER) {
      event.preventDefault()
      event.stopImmediatePropagation()
    } else {
      this.tap = { x, y, at }
      this.moved = null
    }
  }

  toggle({ currentTarget, detail }) {
    this.moved = this.tap
    this.commitTyping()
    const set = this.setOf(currentTarget)
    if (set.completed_at) return this.undo(set)

    const byKeyboard = detail === 0
    if (this.finishSet(set) && byKeyboard && this.current) part(this.rowOf(this.current), "done").focus({ preventScroll: true })
  }

  finishSet(set) {
    const missing = this.workout.missingField(set)
    if (missing) return this.askFor(set, missing)

    this.hint = null
    this.undoable = { set, rest: this.timer.rest, current: this.current }
    this.workout.finishSet(set)
    this.save(set, "load_kg", this.workout.amountField(set), "completed_at")

    const following = this.workout.nextAfter(set)
    if (!this.workout.finished) {
      const round = this.roundOf(set)
      const more = following || !this.workout.planned_workout_id
      this.timer.start(more && round.every((other) => other.completed_at) ? restAfter(round) : 0)
    }
    this.current = following
    this.render()
    this.reveal()
    return true
  }

  askFor(set, field) {
    this.current = set
    this.hint = { set, text: `Enter ${field === "load_kg" ? "kg" : field} first.` }
    this.render()
    this.inputOf(set, field).focus()
    return false
  }

  undo(set) {
    set.completed_at = null
    this.save(set, "completed_at")

    this.current = set
    if (this.undoable?.set === set) {
      this.timer.rest = this.undoable.rest
      this.current = this.undoable.current ?? set
      this.undoable = null
    }
    this.render()
    this.reveal()
  }

  addRound({ currentTarget }) {
    this.moved = this.tap
    const block = this.blockAt(currentTarget)
    const added = this.workout.addRound(block)
    if (!this.current || block.sets.every((set) => set.completed_at)) this.current = added[0]
    this.layOut()
    this.render()
    added.forEach((set) => this.save(set))
  }

  openPicker() {
    this.exercisePickerOutlet.open()
  }

  addExercise({ detail }) {
    const set = this.workout.addExercise(detail)
    this.current ??= set
    this.layOut()
    this.render()
    this.save(set)
    this.rowOf(set).scrollIntoView({ block: "center", behavior: scrolling() })
    this.loadLastTimes()
  }

  async loadLastTimes() {
    for (const [id, exercise] of Object.entries(this.workout.exercises)) {
      if (exercise.previous || exercise.loading) continue

      exercise.loading = true
      try {
        const response = await sendJSON("GET", `${this.urlValue}/exercises/${id}`)
        if (!response.ok) continue

        const { notes, ...details } = await response.json()
        Object.assign(exercise, details, { notes: exercise.notes ?? notes })
        this.render()
      } catch {
        // Asked for again after the next save that gets through.
      } finally {
        exercise.loading = false
      }
    }
  }

  openSetMenu({ currentTarget }) {
    const sets = [...currentTarget.closest("[data-log-target=round]").querySelectorAll("[data-id]")].map((row) => this.setOf(row))

    this.openMenu(this.setMenuTarget, sets.map((set) => {
      const options = clone(this.setOptionsTarget)
      options.dataset.id = set.id
      part(options, "title").textContent = this.workout.title(set)
      options.querySelectorAll("[data-type]").forEach((button) => button.setAttribute("aria-pressed", button.dataset.type === set.set_type))
      return options
    }))
  }

  openExerciseMenu({ currentTarget }) {
    const block = this.blockAt(currentTarget)

    this.openMenu(this.exerciseMenuTarget, block.exercises.map((id) => {
      const options = clone(this.exerciseOptionsTarget)
      const notes = options.querySelector("textarea")
      options.dataset.exerciseId = notes.dataset.exerciseId = id
      options.dataset.firstSet = block.sets[0].id
      notes.value = this.workout.exercises[id].notes ?? ""
      part(options, "title").textContent = this.workout.exercises[id].name
      return options
    }))
  }

  openMenu(menu, contents) {
    this.moved = this.tap
    part(menu, "list").replaceChildren(...contents)
    menu.showModal()
  }

  // A menu can be open for a set that was just removed elsewhere.
  closeOutdatedMenus() {
    for (const menu of [this.setMenuTarget, this.exerciseMenuTarget]) {
      const ids = [...menu.querySelectorAll("[data-id], [data-first-set]")].map(({ dataset }) => dataset.id ?? dataset.firstSet)
      if (!ids.every((id) => this.workout.find(id))) menu.close()
    }
  }

  dismiss({ target, currentTarget }) {
    if (target === currentTarget) currentTarget.close()
  }

  changeType({ currentTarget }) {
    const set = this.setOf(currentTarget)
    set.set_type = currentTarget.dataset.type
    this.setMenuTarget.close()
    this.save(set)
    this.layOut()
    this.render()
  }

  removeSet({ currentTarget }) {
    this.setMenuTarget.close()
    this.removeSets([this.setOf(currentTarget)])
  }

  async removeExercise({ currentTarget }) {
    const { exerciseId, firstSet } = currentTarget.closest("[data-exercise-id]").dataset
    const sets = this.workout.blockOf(this.workout.find(firstSet)).sets.filter((set) => set.exercise_id === exerciseId)
    const finished = sets.filter((set) => set.completed_at).length
    const { name } = this.workout.exercises[exerciseId]

    this.exerciseMenuTarget.close()
    if (finished && !await this.confirm(`${name} has ${count(finished, "finished set")}.`, `Remove ${name}`, "Keep it")) return
    this.removeSets(sets)
  }

  removeSets(sets) {
    this.workout.remove(sets)
    if (sets.includes(this.undoable?.set)) this.undoable = null
    this.layOut()
    this.render()
    sets.forEach((set) => outbox.put(this.pathOf(set), "DELETE"))
  }

  confirm(question, proceed, keep) {
    const dialog = this.confirmTarget
    part(dialog, "question").textContent = question
    part(dialog, "proceed").textContent = proceed
    part(dialog, "keep").textContent = keep
    dialog.returnValue = ""
    this.moved = this.tap
    dialog.showModal()

    return new Promise((resolve) => dialog.addEventListener("close", () => resolve(dialog.returnValue === "yes"), { once: true }))
  }

  startRest() {
    const latest = this.undoable?.set ?? this.current
    this.timer.start(restAfter(this.roundOf(latest)) || DEFAULT_REST)
    this.tick()
  }

  shiftRest({ params }) {
    this.timer.shift(params.seconds)
    this.tick()
  }

  skipRest() {
    this.timer.clear()
    this.tick()
  }

  async finishWorkout() {
    this.commitTyping()
    const left = this.workout.sets.length - this.workout.finishedSets.length

    if (!this.workout.finishedSets.length) return this.discard()
    if (left && !await this.confirm(`${count(left, "set")} ${left === 1 ? "is" : "are"} not done.`, "Finish anyway", "Keep logging")) return

    const { sets } = this.workout
    this.beforeFinish = { sets, removed: sets.filter((set) => !set.completed_at), current: this.current }
    this.workout.finish()
    this.timer.clear()
    this.current = undefined
    this.moved = this.tap
    this.layOut()
    this.render()
    this.beforeFinish.removed.forEach((set) => outbox.forget(this.pathOf(set)))
    outbox.put(this.urlValue, "PATCH", { finished_at: this.workout.finished_at })
    scrollTo({ top: 0, behavior: scrolling() })
  }

  reopen() {
    const { sets, removed, current } = this.beforeFinish
    const kept = this.workout.sets
    this.workout.sets = [...sets.filter((set) => removed.includes(set) || kept.includes(set)), ...kept.filter((set) => !sets.includes(set))]
    this.workout.finished_at = null
    this.current = current
    this.beforeFinish = null
    this.moved = this.tap
    this.layOut()
    this.render()
    this.reveal()
    outbox.put(this.urlValue, "PATCH", { finished_at: null })
    removed.forEach((set) => this.save(set))
  }

  async discard() {
    const finished = this.workout.finishedSets.length
    const question = finished ? `${count(finished, "finished set")} will be deleted.` : "Nothing is logged yet."
    if (!await this.confirm(question, "Discard workout", this.workout.finished ? "Keep it" : "Keep logging")) return

    const response = await outbox.sendNow("DELETE", this.urlValue)
    if (response?.ok || response?.status === 404) {
      outbox.forget(this.urlValue)
      this.timer.clear()
      Turbo.visit("/", { action: "replace" })
    } else {
      this.showStatus(response ? "The workout could not be discarded. Reload the page and try again." : "No connection. The workout is not discarded, try again.")
    }
  }

  // Without any changed fields the whole set is written, as for a new one.
  save({ id, ...set }, ...changed) {
    const order = this.workout.sets.map((other) => other.id)
    outbox.put(this.pathOf({ id }), "PUT", { set, order, changed: changed.length ? changed : undefined })
  }

  // Turbo would go on to the browser's own error page, where nothing can be logged.
  stayHere(event) {
    event.preventDefault()
    Turbo.navigator.currentVisit?.fail()
    this.showStatus("No connection. You can go on logging here.")
  }

  renderSaving() {
    for (const row of this.setTargets) {
      const set = this.setOf(row)
      const problem = part(row, "problem")
      const text = outbox.problem(this.pathOf(set))?.message ?? (this.hint?.set === set ? this.hint.text : "")
      if (problem.textContent !== text) problem.textContent = text
      problem.hidden = !text
    }

    const { waiting, trouble } = outbox
    const rejected = outbox.entries.filter((entry) => !waiting.some((other) => other.path === entry.path))
    const sets = waiting.filter(isSet).length
    const amount = sets ? `${count(sets, "set")} waiting` : "changes waiting"

    this.signInTarget.hidden = true
    if (waiting.length && trouble === "signed out") {
      this.showStatus(`Signed out, ${amount}.`)
      this.signInTarget.hidden = false
    } else if (waiting.length && trouble) {
      this.showStatus(`${trouble === "offline" ? "Offline" : "Not saved yet"}, ${amount}${outbox.survivesReload ? "" : ". Keep this page open"}`)
    } else if (waiting.length) {
      this.showStatus("Saving")
    } else if (rejected.length) {
      const noun = rejected.every(isSet) ? "set" : "change"
      this.showStatus(outbox.problem(this.urlValue)?.message ?? `${count(rejected.length, noun)} not saved`)
    } else {
      this.showStatus("")
    }

    if (!waiting.length) this.loadLastTimes()
    if (!waiting.length && this.behind) {
      this.behind = false
      this.refresh()
    }
  }

  showStatus(text) {
    if (this.statusTextTarget.textContent !== text) this.statusTextTarget.textContent = text
    this.statusTarget.hidden = !text
    this.statusTarget.toggleAttribute("data-quiet", text === "Saving")
  }

  layOut() {
    const { blocks } = this.workout
    const rows = new Map(this.setTargets.map((row) => [row.dataset.id, row]))
    const sections = this.blockTargets

    arrange(this.blocksTarget, blocks.map((block, index) => {
      const section = sections[index] ?? this.copyOf(block.sets[0], "[data-log-target=block]")
      const list = part(section, "rounds")
      const rounds = [...list.children]

      arrange(list, block.rounds.map((round, place) => {
        const element = rounds[place] ?? this.copyOf(round[0], "[data-log-target=round]")
        arrange(part(element, "sets"), round.map((set) => rows.get(set.id) ?? this.newRow(set)))
        return element
      }))
      return section
    }))
  }

  copyOf(set, selector) {
    const { tracking_type } = this.workout.exerciseOf(set)
    const template = this.blockTemplateTargets.find((other) => other.dataset.trackingType === tracking_type)
    return template.content.querySelector(selector).cloneNode(true)
  }

  newRow(set) {
    const row = this.copyOf(set, "[data-log-target=set]")
    row.dataset.id = set.id
    return row
  }

  render() {
    const { workout } = this
    const { blocks, sets, finished } = workout
    const done = workout.finishedSets.length

    // It can have been removed here or on another device.
    if (this.current && !sets.includes(this.current)) this.current = workout.nextToDo
    blocks.forEach((block, index) => this.renderBlock(this.blocksTarget.children[index], block))

    this.progressTarget.textContent = `${done === sets.length && (finished || !done) ? "" : `${done} of `}${count(sets.length, "set")}`
    this.runningTarget.hidden = finished
    this.finishedTargets.forEach((element) => (element.hidden = !finished))
    if (finished) this.durationTarget.textContent = count(Math.round((Date.parse(workout.finished_at) - Date.parse(workout.started_at)) / 60_000), "minute")
    this.columnsTarget.hidden = !sets.length
    this.emptyTarget.hidden = sets.length > 0
    this.addTarget.classList.toggle("button-primary", !sets.length)

    this.timerTarget.hidden = finished && !this.beforeFinish
    this.startRestTarget.hidden = finished || !this.current
    this.allDoneTarget.hidden = finished || !sets.length || done < sets.length
    this.reopenTarget.hidden = !finished
    this.nextTextTarget.textContent = this.nextText
    if (this.notesTarget !== this.typed) this.notesTarget.value = workout.notes ?? ""
    this.tick()
    this.renderSaving()
  }

  get nextText() {
    if (this.workout.finished) return "Workout finished"
    if (this.current) return `Next: ${this.workout.title(this.current)}`

    return this.workout.sets.length ? "All sets done" : "No sets yet"
  }

  renderBlock(section, block) {
    const { workout } = this
    const notes = block.exercises.map((id) => workout.exercises[id].notes).filter(Boolean).join("\n")

    section.setAttribute("aria-label", block.title)
    part(section, "title").textContent = block.title
    part(section, "target").textContent = workout.target(block)
    part(section, "note").textContent = notes
    part(section, "note").hidden = !notes
    part(section, "add").textContent = block.isSuperset ? "Add round" : "Add set"
    part(section, "more").setAttribute("aria-label", `More for ${block.title}`)

    block.rounds.forEach((round, index) => {
      const element = part(section, "rounds").children[index]
      const label = part(element, "label")
      label.textContent = workout.label(round[0], block)
      label.setAttribute("aria-label", `Options for ${round.map((set) => workout.title(set, block)).join(" and ")}`)
      round.forEach((set, place) => this.renderSet(part(element, "sets").children[place], set, block))
    })
  }

  renderSet(row, set, block) {
    const { workout } = this
    const title = workout.title(set, block)
    const previous = workout.previousParts(set)
    const done = Boolean(set.completed_at)
    const current = set === this.current

    row.toggleAttribute("data-done", done)
    current ? row.setAttribute("aria-current", "step") : row.removeAttribute("aria-current")
    row.setAttribute("aria-label", title)
    part(row, "caption").textContent = workout.caption(set, block)
    part(row, "previous").replaceChildren(...previous.flatMap((text) => [Object.assign(document.createElement("span"), { textContent: text }), " "]))
    part(row, "last").disabled = done || current
    part(row, "last").setAttribute("aria-label", `Go to ${title}, ${workout.lastTime(set) ? "last time " : ""}${previous.join(" ").replace("First", "first")}`)
    part(row, "done").setAttribute("aria-label", `${done ? "Undo" : "Finish"} ${title}`)

    for (const input of row.querySelectorAll("input")) {
      const text = this.text(set, input.name)
      if (input !== this.typed && input.value !== text) input.value = text
      input.style.setProperty("--length", input.value.length)
      input.setAttribute("aria-label", `${title}, ${{ load_kg: workout.isWeighted(set) ? "kg" : "added kg", rpe: "RPE" }[input.name] ?? input.name}`)

      const difference = input.closest("label").querySelector("[data-part=difference]")
      if (!difference) continue
      difference.textContent = workout.difference(set, input.name)
      difference.toggleAttribute("data-down", difference.textContent.startsWith("−"))
    }
  }

  tick() {
    const { timer, workout } = this
    const left = timer.secondsLeft
    const resting = left > 0
    const over = !resting && timer.rest !== null

    if (!workout.finished) show(this.elapsedTarget, clock(Math.max(0, (Date.now() - Date.parse(workout.started_at)) / 1000)))
    this.restTarget.hidden = !resting
    this.nextTarget.hidden = resting
    this.nextTarget.toggleAttribute("data-over", over)
    this.restOverTarget.hidden = !over
    this.finishTarget.hidden = workout.finished || !workout.sets.length || !(resting || this.allDoneTarget.hidden)
    this.restLineTarget.style.width = `${resting ? Math.min(100, left / timer.rest.total * 100) : 0}%`
    if (resting) {
      show(this.restLeftTarget, clock(left))
      show(this.restTotalTarget, clock(timer.rest.total))
    } else if (over && this.wasResting) {
      navigator.vibrate?.([300, 150, 300])
    }
    this.wasResting = resting
  }

  reveal() {
    if (this.current) this.rowOf(this.current).scrollIntoView({ block: "center", behavior: scrolling() })
  }

  text(set, field) {
    const value = this.workout.value(set, field)
    return field === "load_kg" ? loadValue(value, this.workout.isWeighted(set)) : String(plainNumber(value))
  }

  commitTyping() {
    if (document.activeElement.matches("[data-log-target=set] input, .log-text textarea")) document.activeElement.blur()
  }

  setOf(element) {
    return this.workout.find(element.closest("[data-id]").dataset.id)
  }

  rowOf(set) {
    return this.setTargets.find((row) => row.dataset.id === set.id)
  }

  inputOf(set, field) {
    return this.rowOf(set).querySelector(`input[name=${field}]`)
  }

  roundOf(set) {
    return this.workout.blockOf(set).rounds.find((round) => round.includes(set))
  }

  blockAt(element) {
    return this.workout.blocks[this.blockTargets.indexOf(element.closest("[data-log-target=block]"))]
  }

  pathOf(set) {
    return `${this.urlValue}/sets/${set.id}`
  }

  // An exercise added while offline is not in the page after a reload, but the picker lists it.
  knows(id) {
    const option = !this.workout.exercises[id] && this.element.querySelector(`#exercise-picker [data-id="${id}"]`)
    if (option) this.workout.exercises[id] = { name: option.dataset.name, tracking_type: option.dataset.trackingType, notes: null }
    return id in this.workout.exercises
  }
}

function restAfter(round) {
  const planned = round.map((set) => set.rest_seconds).filter((seconds) => seconds !== null)
  return planned.length ? Math.max(...planned) : DEFAULT_REST
}

function isSet({ path }) {
  return path.includes("/sets/")
}

function arrange(parent, children) {
  children.forEach((child, index) => {
    if (parent.children[index] !== child) parent.insertBefore(child, parent.children[index] ?? null)
  })
  while (parent.children.length > children.length) parent.lastElementChild.remove()
}

function part(element, name) {
  return element.querySelector(`[data-part=${name}]`)
}

function clone(template) {
  return template.content.firstElementChild.cloneNode(true)
}

function show(element, text) {
  if (element.textContent !== text) element.textContent = text
}

function scrolling() {
  return matchMedia("(prefers-reduced-motion: reduce)").matches ? "auto" : "smooth"
}
