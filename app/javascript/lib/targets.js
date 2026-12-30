const WHOLE = /^\d{1,3}$/
const DECIMAL = /^[+-]?\d{1,4}(\.\d+)?$/
const RANGE = /^(\d{1,3})(?:\s*[-–—]\s*(\d{1,3}))?$/
const CLOCK = /^(\d{1,2}):([0-5]\d)$/

const readers = {
  sets(text) {
    if (!WHOLE.test(text) || +text < 1 || +text > 99) throw new Error("Type how many sets, like 3.")
    return { count: +text, text: `${+text}` }
  },

  reps(text) {
    const range = text.replace(/\s*reps?$/i, "").match(RANGE)
    const [min, max] = [range?.[1], range?.[2] ?? range?.[1]].map(Number).sort((a, b) => a - b)
    if (!(min >= 1)) throw new Error("Type reps like 8 or 6-8.")
    return { attributes: { target_reps_min: min, target_reps_max: max }, text: min === max ? `${min}` : `${min}–${max}` }
  },

  seconds(text) {
    const seconds = duration(text)
    if (!(seconds >= 1)) throw new Error("Type a time like 20 or 1:30.")
    return { attributes: { target_seconds: seconds }, text: `${seconds} s` }
  },

  load(text, { weighted }) {
    const plain = text.replace(/\s*kg$/i, "")
    if (!weighted && /^bw$/i.test(plain)) return { attributes: { target_load_kg: null }, text: "BW" }

    const typed = plain.replace(/^bw\s*(?=[+-])/i, "").replace(/^([+-])\s+/, "$1").replace(",", ".")
    const load = DECIMAL.test(typed) ? Math.round(typed * 100) / 100 : NaN
    if (weighted && !(load >= 0)) throw new Error(load < 0 ? "This load cannot be negative." : "Type a load in kg, like 82.5.")
    if (Number.isNaN(load)) throw new Error("Type added kg like +10, assistance like -15, or BW.")

    return { attributes: { target_load_kg: load }, text: loadText(load, weighted) }
  },

  rpe(text) {
    const typed = text.replace(/^rpe\s*/i, "").replace(",", ".")
    const rpe = DECIMAL.test(typed) ? Math.round(typed * 10) / 10 : NaN
    if (!(rpe >= 1 && rpe <= 10)) throw new Error("Type an RPE from 1 to 10.")
    return { attributes: { target_rpe: rpe }, text: `${rpe}` }
  },

  rest(text) {
    const seconds = /^\d$/.test(text) ? text * 60 : duration(text)
    if (!(seconds < 3600)) throw new Error("Type rest like 3:00 or 180.")
    return { attributes: { rest_seconds: seconds }, text: `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}` }
  }
}

const EMPTY = {
  reps: { target_reps_min: null, target_reps_max: null },
  seconds: { target_seconds: null },
  load: { target_load_kg: null },
  rpe: { target_rpe: null },
  rest: { rest_seconds: null }
}

export function readTarget(field, typed, trackingType) {
  const kind = field === "amount" ? (trackingType === "hold" ? "seconds" : "reps") : field
  const text = typed.trim().replace("−", "-")
  if (!text && EMPTY[kind]) return { attributes: EMPTY[kind], text: "" }

  return readers[kind](text, { weighted: trackingType === "weighted" })
}

function duration(text) {
  const [, minutes, seconds] = text.match(CLOCK) ?? []
  if (minutes) return minutes * 60 + +seconds

  const [, amount, unit] = text.match(/^(\d{1,4})\s*(s|sec|m|min)?$/i) ?? []
  return amount ? amount * (/^m/i.test(unit) ? 60 : 1) : NaN
}

function loadText(load, weighted) {
  if (weighted) return `${load} kg`
  return load === 0 ? "BW" : `${load > 0 ? "+" : "−"}${Math.abs(load)} kg`
}
