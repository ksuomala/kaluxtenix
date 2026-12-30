import { plainNumber, loadText, targetText } from "lib/format"
import { changesIn } from "lib/outbox"

const TYPE_NAMES = { warmup: "Warm-up", drop: "Drop", failure: "Failure" }

// The workout as the browser knows it. Grouping, numbering and prefilling follow SetBlocks, PreviousSets and WorkoutLog.
export class WorkoutState {
  #known = new Map()
  sets = []
  exercises = {}

  constructor(workout) {
    this.update(workout)
  }

  update({ sets, exercises, ...workout }) {
    Object.assign(this, workout)
    this.sets = sets.map((set) => this.#know(set))
    for (const [id, exercise] of Object.entries(exercises)) this.exercises[id] = Object.assign(this.exercises[id] ?? {}, exercise)
  }

  get finished() {
    return this.finished_at !== null
  }

  get finishedSets() {
    return this.sets.filter((set) => set.completed_at)
  }

  get blocks() {
    const groups = []
    let last
    for (const set of this.sets) {
      const group = set.superset_group ? `superset ${set.superset_group}` : set.exercise_id
      group === last ? groups.at(-1).push(set) : groups.push([set])
      last = group
    }
    return groups.map((sets) => this.#block(sets))
  }

  // In the order they are shown, which is by round in a superset.
  get shownSets() {
    return this.blocks.flatMap((block) => block.sets)
  }

  find(id) {
    return this.sets.find((set) => set.id === id)
  }

  blockOf(set) {
    return this.blocks.find((block) => block.sets.includes(set))
  }

  exerciseOf(set) {
    return this.exercises[set.exercise_id]
  }

  amountField(set) {
    return this.exerciseOf(set).tracking_type === "hold" ? "seconds" : "reps"
  }

  isWeighted(set) {
    return this.exerciseOf(set).tracking_type === "weighted"
  }

  title(set, block = this.blockOf(set)) {
    return `${this.exerciseOf(set).name}, ${isWarmup(set) ? "warm-up" : "set"} ${this.number(set, block)}`
  }

  label(set, block) {
    return isWarmup(set) ? "W" : String(this.number(set, block))
  }

  number(set, block) {
    return block.sets.filter((other) => isAlike(other, set)).indexOf(set) + 1
  }

  caption(set, block) {
    const type = TYPE_NAMES[set.set_type]
    return block.isSuperset ? [this.exerciseOf(set).name, type?.toLowerCase()].filter(Boolean).join(", ") : type ?? ""
  }

  // undefined while the server has not told yet, null when there is no such set.
  lastTime(set) {
    const { previous } = this.exerciseOf(set)
    return previous && (previous[isWarmup(set) ? "warmup" : "other"][this.sets.filter((other) => isAlike(other, set)).indexOf(set)] ?? null)
  }

  previousParts(set) {
    const last = this.lastTime(set)
    if (last === undefined) return ["–"]
    if (last === null) return ["First time"]

    const hold = this.amountField(set) === "seconds"
    const load = !hold || last.load_kg ? loadText(last.load_kg, this.isWeighted(set)) : null
    return [load, hold ? `${last.seconds} s` : last.reps].filter((part) => part !== null).map((part, index) => index ? `× ${part}` : part)
  }

  value(set, field) {
    if (field === "rpe" || set.completed_at || set[field] !== null) return set[field]

    const last = this.lastTime(set)
    return field === "load_kg"
      ? set.target_load_kg ?? last?.load_kg ?? null
      : last?.[field] ?? (field === "seconds" ? set.target_seconds : set.target_reps_min ?? set.target_reps_max)
  }

  difference(set, field) {
    const last = this.lastTime(set)
    const change = Math.round(((set[field] ?? 0) - (last?.[field] ?? 0)) * 100) / 100
    if (!last || !set.completed_at || isWarmup(set) || !change) return ""

    const unit = { load_kg: "kg", seconds: "s", reps: Math.abs(change) === 1 ? "rep" : "reps" }[field]
    return `${change > 0 ? "+" : ""}${plainNumber(change)} ${unit}`
  }

  missingField(set) {
    return [...(this.isWeighted(set) ? ["load_kg"] : []), this.amountField(set)].find((field) => this.value(set, field) === null)
  }

  target(block) {
    const working = block.rounds.filter((round) => !round.every(isWarmup))
    const rounds = working.length ? working : block.rounds
    const targets = rounds.map((round) => round.map((set) => targetText(set, this.exerciseOf(set))).filter(Boolean).join(", then "))
    const next = rounds.findIndex((round) => round.some((set) => !set.completed_at))
    const target = targets.at(next)
    if (!target) return ""

    const place = new Set(targets).size > 1 && `${block.isSuperset ? "round" : "set"} ${this.number(rounds.at(next)[0], block)}`
    const label = [block.isSuperset && "superset", place].filter(Boolean).join(", ")
    return label ? `${label[0].toUpperCase()}${label.slice(1)}: ${target}` : target
  }

  nextAfter(set) {
    const sets = this.shownSets
    const from = sets.indexOf(set) + 1
    return [...sets.slice(from), ...sets.slice(0, from)].find((other) => !other.completed_at)
  }

  get nextToDo() {
    const latest = this.finishedSets.reduce((one, other) => one && one.completed_at >= other.completed_at ? one : other, undefined)
    return this.finished ? undefined : this.nextAfter(latest)
  }

  finishSet(set) {
    const field = this.amountField(set)
    const values = { load_kg: this.value(set, "load_kg"), [field]: this.value(set, field) }
    // A set added to a finished workout belongs to that day, not to today.
    Object.assign(set, values, { completed_at: this.finished_at ?? new Date().toISOString() })
  }

  addExercise({ id, name, trackingType }) {
    this.exercises[id] ??= { name, tracking_type: trackingType, notes: null }
    this.sets.push(this.#know({
      id: crypto.randomUUID(), exercise_id: id, set_type: "working", superset_group: null,
      target_reps_min: null, target_reps_max: null, target_seconds: null, target_load_kg: null, target_rpe: null, rest_seconds: null,
      reps: null, seconds: null, load_kg: null, rpe: null, completed_at: null
    }))
    return this.sets.at(-1)
  }

  addRound(block) {
    const added = block.exercises.map((id) => {
      const last = block.sets.findLast((set) => set.exercise_id === id)
      const field = this.amountField(last)
      const values = { load_kg: this.value(last, "load_kg"), [field]: this.value(last, field), rpe: null, completed_at: null }
      return this.#know({ ...last, ...values, id: crypto.randomUUID() })
    })
    const end = Math.max(...block.sets.map((set) => this.sets.indexOf(set))) + 1
    this.sets.splice(end, 0, ...added)
    return added
  }

  remove(sets) {
    this.sets = this.sets.filter((set) => !sets.includes(set))
  }

  finish() {
    // The phone's clock can be behind the server's, whose times are more exact than ours.
    this.finished_at = new Date(Math.max(Date.now(), Date.parse(this.started_at) + 1)).toISOString()
    this.sets = this.finishedSets
  }

  // Applies a change that the server may not have, the way the server will.
  replay({ kind, id, method, body }) {
    if (kind === "workout") {
      if (body.finished_at && !this.finished) this.sets = this.finishedSets
      Object.assign(this, body)
    } else if (kind === "exercise") {
      Object.assign(this.exercises[id] ?? {}, body)
    } else if (method === "DELETE") {
      this.sets = this.sets.filter((set) => set.id !== id)
    } else {
      const shown = this.find(id)
      shown ? Object.assign(shown, changesIn(body)) : this.#place(this.#know({ id, ...body.set }), body.order)
    }
  }

  // A set stays the same object, also when it is removed and comes back, because the page refers to it.
  #know(set) {
    const known = Object.assign(this.#known.get(set.id) ?? {}, set)
    this.#known.set(set.id, known)
    return known
  }

  // As Workout#place_set does it.
  #place(set, order) {
    const before = order.slice(0, order.indexOf(set.id))
    const previous = this.sets.findLastIndex((other) => before.includes(other.id))
    const following = this.sets.findIndex((other) => order.includes(other.id))
    this.sets.splice(previous >= 0 ? previous + 1 : following >= 0 ? following : this.sets.length, 0, set)
  }

  #block(sets) {
    const exercises = [...new Set(sets.map((set) => set.exercise_id))]
    const alternate = (some) => {
      const queues = exercises.map((id) => some.filter((set) => set.exercise_id === id))
      return Array.from({ length: Math.max(...queues.map((queue) => queue.length)) }, (_, round) =>
        queues.filter((queue) => queue[round]).map((queue) => queue[round]))
    }
    const rounds = exercises.length === 1
      ? sets.map((set) => [set])
      : [...alternate(sets.filter(isWarmup)), ...alternate(sets.filter((set) => !isWarmup(set)))]

    return { exercises, rounds, sets: rounds.flat(), isSuperset: exercises.length > 1, title: exercises.map((id) => this.exercises[id].name).join(" + ") }
  }
}

function isWarmup(set) {
  return set.set_type === "warmup"
}

function isAlike(one, other) {
  return one.exercise_id === other.exercise_id && isWarmup(one) === isWarmup(other)
}
