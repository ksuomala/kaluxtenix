import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"
import { ask } from "lib/ask"
import { guardHistory } from "lib/history_guard"
import { sendJSON } from "lib/send_json"
import { readTarget } from "lib/targets"

const LEAVING = "a[href], button[type=submit], button:not([type])"
const FIELD_OF = {
  target_reps_min: "amount", target_reps_max: "amount", target_seconds: "amount",
  target_load_kg: "load", target_rpe: "rpe", rest_seconds: "rest"
}

export default class extends Controller {
  static targets = [
    "name", "week", "day", "labels", "blocks", "block", "exercise", "line", "addButton",
    "notice", "saved", "saveBar", "saveButton", "announcement", "blockTemplate", "exerciseTemplate"
  ]
  static outlets = ["exercise-picker"]
  static values = { id: String, url: String, method: String, version: String, resetUrl: String }

  connect() {
    this.arrange()
    this.original = this.state
    this.releaseHistory = guardHistory((event) => this.holdHistory(event))
  }

  disconnect() {
    this.releaseHistory()
  }

  select({ target }) {
    if (target.matches("[data-field]:is(input)")) target.select()
  }

  tidy({ target }) {
    if (target.dataset.field === "type") return this.changeType(target)
    if (!target.matches("input[data-field]")) return

    const read = this.read(target)
    if (read) target.value = read.text
    this.refresh()
  }

  edited({ target }) {
    this.report(target, "")
    this.refresh()
  }

  // Leaving a field can add a message under it, which would move the button away before the mouse is released.
  keepFocus(event) {
    if (event.target.closest("button") && this.element.contains(document.activeElement)) event.preventDefault()
  }

  next(event) {
    if (!event.target.matches("input")) return

    event.preventDefault()
    const stops = [this.nameTarget, ...this.fields, this.addButtonTarget]
    const next = stops[stops.indexOf(event.target) + 1]
    if (next === this.addButtonTarget && event.target === this.nameTarget) this.pick()
    else next.focus()
  }

  read(input) {
    // Values from the server stay exactly as they are, even ones this page would not accept.
    if (input.value === input.defaultValue && input.dataset.field !== "sets") {
      this.report(input, "")
      return { text: input.value }
    }

    try {
      const read = readTarget(input.dataset.field, input.value, input.closest("[data-tracking-type]").dataset.trackingType)
      this.report(input, "")
      return read
    } catch (error) {
      this.report(input, error.message)
    }
  }

  report(input, message) {
    input.dataset.problem = message
    input.setAttribute("aria-invalid", Boolean(message))

    const scope = input.closest("[data-planned-workout-target=line], .plan-name")
    if (!scope) return
    const problems = new Set([...scope.querySelectorAll("input")].map((other) => other.dataset.problem).filter(Boolean))
    part(scope, "problem").textContent = [...problems].join(" ")
    part(scope, "problem").hidden = problems.size === 0
  }

  pick() {
    this.exercisePickerOutlet.open()
  }

  add({ detail: { id, name, trackingType } }) {
    const template = this.exerciseTemplateTargets.find((other) => other.dataset.trackingType === trackingType)
    const exercise = copyOf(template)
    exercise.setAttribute("aria-label", name)
    part(exercise, "name").textContent = name

    for (const line of linesOf(exercise)) line.dataset.sets = JSON.stringify(setsOf(line).map((set) => ({ ...set, exercise_id: id })))

    this.blocksTarget.append(this.newBlock(exercise))
    this.rearranged()
    inputsOf(exercise)[0].focus()
  }

  remove({ currentTarget }) {
    const exercise = exerciseOf(currentTarget)
    const block = blockOf(exercise)
    const index = this.exerciseTargets.indexOf(exercise)

    exercise.remove()
    if (exercisesOf(block).length === 0) block.remove()
    if (exercisesOf(block).length === 1) block.dataset.supersetGroup = ""
    this.rearranged(`${exercise.ariaLabel} removed`)
    const next = this.exerciseTargets[index] ?? this.exerciseTargets.at(-1)
    next ? part(next, "remove").focus() : this.addButtonTarget.focus()
  }

  move({ currentTarget, params: { step } }) {
    const exercise = exerciseOf(currentTarget)
    const block = blockOf(exercise)
    const inside = exercisesOf(block)
    const neighbour = inside[inside.indexOf(exercise) + step]

    if (neighbour) shift(exercise, neighbour, step)
    else shift(block, step < 0 ? block.previousElementSibling : block.nextElementSibling, step)

    this.rearranged(`${exercise.ariaLabel} is now ${this.exerciseTargets.indexOf(exercise) + 1} of ${this.exerciseTargets.length}`)
    const button = currentTarget.disabled ? part(exercise, step < 0 ? "down" : "up") : currentTarget
    button.focus()
  }

  join({ currentTarget }) {
    const exercise = exerciseOf(currentTarget)
    const block = blockOf(exercise)
    const following = block.nextElementSibling
    const names = [...exercisesOf(block), ...exercisesOf(following)].map((other) => other.ariaLabel).join(" and ")

    block.dataset.supersetGroup ||= following.dataset.supersetGroup
    block.append(...exercisesOf(following))
    following.remove()
    this.rearranged(`${names} are a superset`)
    part(block, "split").focus()
  }

  split({ currentTarget }) {
    const block = blockOf(currentTarget)
    const [first, ...others] = exercisesOf(block)

    block.dataset.supersetGroup = ""
    block.after(...others.map((exercise) => this.newBlock(exercise)))
    this.rearranged("Superset split")
    part(first, "join").focus()
  }

  addWarmup({ currentTarget }) {
    const exercise = exerciseOf(currentTarget)
    const lines = linesOf(exercise)
    const template = this.exerciseTemplateTargets.find((other) => other.dataset.trackingType === exercise.dataset.trackingType)
    const line = linesOf(copyOf(template))[0]

    line.dataset.sets = JSON.stringify([{ ...setsOf(line)[0], exercise_id: setsOf(lines[0])[0].exercise_id }])
    fieldOf(line, "type").value = "warmup"
    fieldOf(line, "sets").value = "1"
    const first = lines.find((other) => fieldOf(other, "type").value !== "warmup")
    first ? first.before(line) : lines.at(-1).after(line)
    this.rearranged()
    fieldOf(line, "sets").focus()
  }

  addLine({ currentTarget }) {
    const exercise = exerciseOf(currentTarget)
    const last = linesOf(exercise).at(-1)
    const line = last.cloneNode(true)

    line.dataset.sets = JSON.stringify([{ ...setsOf(last).at(-1), id: null }])
    // A cloned select goes back to its first option.
    fieldOf(line, "type").value = fieldOf(last, "type").value
    fieldOf(line, "sets").value = "1"
    last.after(line)
    this.rearranged()
    fieldOf(line, "type").focus()
  }

  removeLine({ currentTarget }) {
    const exercise = exerciseOf(currentTarget)
    currentTarget.closest("[data-planned-workout-target=line]").remove()
    this.rearranged()
    fieldOf(exercise, "sets").focus()
  }

  // Warm-ups come first, so a line that becomes one moves there.
  changeType(select) {
    const line = select.closest("[data-planned-workout-target=line]")
    const lines = linesOf(exerciseOf(line))
    const first = lines.find((other) => other !== line && fieldOf(other, "type").value !== "warmup")
    if (select.value === "warmup" && first && lines.indexOf(first) < lines.indexOf(line)) first.before(line)

    this.rearranged()
    select.focus()
  }

  newBlock(...exercises) {
    const block = copyOf(this.blockTemplateTarget)
    block.append(...exercises)
    return block
  }

  rearranged(announcement = "") {
    this.arrange()
    this.announcementTarget.textContent = announcement
    this.refresh()
  }

  arrange() {
    const blocks = [...this.blocksTarget.children]
    this.labelsTarget.hidden = blocks.length === 0

    blocks.forEach((block, position) => {
      const exercises = exercisesOf(block)
      part(block, "superset").hidden = exercises.length < 2

      exercises.forEach((exercise, index) => {
        const last = index === exercises.length - 1
        part(exercise, "up").disabled = position === 0 && index === 0
        part(exercise, "down").disabled = position === blocks.length - 1 && last
        part(exercise, "join").hidden = position === blocks.length - 1 || !last
        this.arrangeLines(exercise)
      })
    })
  }

  arrangeLines(exercise) {
    const lines = linesOf(exercise)

    lines.forEach((line, index) => {
      const type = fieldOf(line, "type")
      part(line, "type").hidden = lines.length === 1 && type.value === "working"
      part(line, "removeLine").hidden = lines.length === 1

      const place = lines.length > 1 ? [`line ${index + 1}`] : []
      type.setAttribute("aria-label", [exercise.ariaLabel, ...place, "kind of sets"].join(", "))
      for (const input of inputsOf(line)) input.setAttribute("aria-label", [exercise.ariaLabel, ...place, input.dataset.label].join(", "))
    })
  }

  async save(event) {
    event.preventDefault()
    const location = await this.store()
    if (!location) return

    this.dispatch("saved")
    Turbo.visit(location, { frame: "program", action: "replace" })
  }

  async store() {
    const plan = this.plan()
    if (!plan) return

    // Anything typed while the request is under way would be lost when the saved workout is loaded.
    this.element.inert = true
    this.say("")
    let response, body
    try {
      response = await sendJSON(this.methodValue, this.urlValue, plan)
      body = await response.json().catch(() => null)
    } catch {
      this.say("No connection. Your changes are not saved yet, try again.")
    }
    this.element.inert = false

    if (response?.ok) {
      this.original = this.state
      this.versionValue = body.version
      return response.headers.get("Location")
    }
    if (response) this.explain(response.status, body)
    this.saveButtonTarget.focus()
  }

  plan() {
    this.report(this.nameTarget, this.nameTarget.value.trim() ? "" : "Name the workout.")
    const reads = new Map(this.fields.map((input) => [input, this.read(input)]))
    const wrong = [this.nameTarget, ...this.fields].filter((input) => input.dataset.problem)

    if (wrong.length > 0) {
      this.say("Nothing is saved yet. Check the marked fields.")
      wrong[0].focus()
      return
    }

    this.lineOfSet = []
    const groups = new Set(this.blockTargets.map((block) => +block.dataset.supersetGroup).filter(Boolean))
    let previous = null
    const sets = [...this.blocksTarget.children].flatMap((block) => {
      const superset = exercisesOf(block).length > 1
      let group = +block.dataset.supersetGroup || null
      if ((superset && !group) || (group && group === previous)) group = freeNumber(groups)
      previous = group
      return this.setsOfBlock(block, group, reads)
    })

    return {
      id: this.idValue, version: this.versionValue, name: this.nameTarget.value.trim(),
      week: +this.weekTarget.value || null, day: +this.dayTarget.value || null, sets
    }
  }

  setsOfBlock(block, group, reads) {
    const entries = exercisesOf(block).flatMap(linesOf).flatMap((line) =>
      this.setsOfLine(line, reads).map((set) => ({ line, set: { ...set, superset_group: group } })))

    const ordered = keepStoredOrder(entries, JSON.parse(block.dataset.setIds))
    this.lineOfSet.push(...ordered.map(({ line }) => line))
    return ordered.map(({ set }) => set)
  }

  setsOfLine(line, reads) {
    const sets = setsOf(line)
    const changes = inputsOf(line).map((input) => reads.get(input).attributes)
    const { count } = reads.get(fieldOf(line, "sets"))

    return Array.from({ length: count }, (_, index) =>
      Object.assign({}, sets[index] ?? { ...sets.at(-1), id: null }, ...changes, { set_type: fieldOf(line, "type").value }))
  }

  explain(status, body) {
    const others = (body?.error?.details ?? []).filter(({ path, message }) => {
      const [, index, attribute] = path.match(/^sets\[(\d+)\]\.(\w+)$/) ?? []
      const line = this.lineOfSet[index]
      if (!line || !FIELD_OF[attribute]) return true

      this.report(fieldOf(line, FIELD_OF[attribute]), `This ${message}.`)
      return false
    })

    if (status === 401) this.say("You are signed out. Sign in again in another tab, then save here.")
    else if (status === 409) this.say("This workout was changed somewhere else after you opened it. Discard to load the newer version.")
    else if (status === 404) this.say("This workout or its program has been deleted.")
    else if (!body?.error) this.say("The workout could not be saved. Reload the page and try again.")
    else this.say(["Nothing is saved yet.", ...others.map(({ path, message }) => `${path} ${message}.`)].join(" "))
  }

  say(message) {
    this.noticeTarget.textContent = message
    this.noticeTarget.hidden = !message
  }

  discard() {
    this.original = this.state
    Turbo.visit(this.resetUrlValue, { frame: "program", action: "replace" })
  }

  get dirty() {
    return this.state !== this.original
  }

  get state() {
    const lines = this.lineTargets.map((line) => [line.dataset.sets, fieldOf(line, "type").value, inputsOf(line).map((input) => input.value)])
    const blocks = [...this.blocksTarget.children].map((block) => exercisesOf(block).map((exercise) => linesOf(exercise).length))
    return JSON.stringify([this.nameTarget.value, this.weekTarget.value, this.dayTarget.value, blocks, lines])
  }

  refresh() {
    if (this.dirty) this.savedTarget.hidden = true
    if (this.methodValue === "PATCH") this.saveBarTarget.hidden = !this.dirty
  }

  guard(event) {
    if (event.metaKey || event.ctrlKey || event.shiftKey || !this.dirty) return
    const control = event.target.closest(LEAVING)
    if (!control || this.element.contains(control) || control.closest("dialog, [data-drops-changes]")) return

    event.preventDefault()
    event.stopPropagation()
    this.leave(() => control.click())
  }

  warn(event) {
    if (this.dirty) event.preventDefault()
  }

  // Turbo cannot cancel the back button, so this steps forward again before asking.
  holdHistory(event) {
    if (this.steps) {
      const steps = this.steps
      this.steps = 0
      event.stopImmediatePropagation()
      this.leave(() => history.go(steps))
    } else if (this.dirty) {
      event.stopImmediatePropagation()
      this.steps = (event.state?.turbo?.restorationIndex ?? 0) - Turbo.navigator.history.currentIndex || -1
      history.go(-this.steps)
    }
  }

  async leave(proceed) {
    const choice = await ask("Save your changes?", `${this.nameTarget.value.trim() || "This workout"} has changes that are not saved.`, [
      { label: "Save changes", value: "save", primary: true, focus: true },
      { label: "Discard", value: "discard" },
      { label: "Keep editing", value: "" }
    ])
    if (choice === "save" && !(await this.store())) return
    if (!choice) return

    this.original = this.state
    proceed()
  }

  get fields() {
    return this.lineTargets.flatMap(inputsOf)
  }
}

const part = (element, name) => element.querySelector(`[data-part=${name}]`)
const copyOf = (template) => template.content.firstElementChild.cloneNode(true)
const blockOf = (element) => element.closest("[data-planned-workout-target=block]")
const exerciseOf = (element) => element.closest("[data-planned-workout-target=exercise]")
const exercisesOf = (block) => [...block.querySelectorAll("[data-planned-workout-target=exercise]")]
const linesOf = (exercise) => [...exercise.querySelectorAll("[data-planned-workout-target=line]")]
const inputsOf = (element) => [...element.querySelectorAll("input[data-field]")]
const fieldOf = (element, name) => element.querySelector(`[data-field=${name}]`)
const setsOf = (line) => JSON.parse(line.dataset.sets)

function shift(element, neighbour, step) {
  step < 0 ? neighbour.before(element) : neighbour.after(element)
}

function freeNumber(taken) {
  let number = 1
  while (taken.has(number)) number++
  taken.add(number)
  return number
}

// Supersets may be stored alternating or one exercise after the other. Untouched ones keep the way they came.
function keepStoredOrder(entries, storedIds) {
  const stored = storedIds.map((id) => entries.find(({ set }) => set.id === id)).filter(Boolean)
  const exercises = [...new Set(stored.map(({ set }) => set.exercise_id))]
  const oneByOne = exercises.flatMap((exercise) => stored.filter(({ set }) => set.exercise_id === exercise))

  return entries.every((entry, index) => entry === oneByOne[index]) ? stored : entries
}
