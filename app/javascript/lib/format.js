// Mirrors FormatHelper, for the parts of a page that change without the server.
// A value that is not a number is text the user typed; it is shown as it is until corrected.

export function plainNumber(value) {
  return typeof value === "number" ? String(Math.round(value * 100) / 100).replace("-", "−") : value ?? ""
}

export function loadValue(value, weighted) {
  if (weighted || typeof value === "string") return plainNumber(value)
  if (!value) return "BW"

  return (value > 0 ? "+" : "") + plainNumber(value)
}

export function loadText(value, weighted) {
  const text = loadValue(value, weighted)
  return text === "BW" ? text : `${text} kg`
}

export function clock(seconds) {
  const hours = Math.floor(seconds / 3600)
  const minutes = Math.floor(seconds / 60) % 60
  const rest = String(Math.floor(seconds % 60)).padStart(2, "0")
  return hours ? `${hours}:${String(minutes).padStart(2, "0")}:${rest}` : `${minutes}:${rest}`
}

export function count(number, noun) {
  return `${number} ${noun}${number === 1 ? "" : "s"}`
}

export function targetText(set, exercise) {
  const reps = [...new Set([set.target_reps_min, set.target_reps_max].filter((limit) => limit !== null))]
  const amount = exercise.tracking_type === "hold"
    ? set.target_seconds && `${set.target_seconds} s`
    : reps.length && `${reps.join("–")} ${reps.length === 1 && reps[0] === 1 ? "rep" : "reps"}`
  const load = set.target_load_kg && loadText(set.target_load_kg, exercise.tracking_type === "weighted")
  const rpe = set.target_rpe && `RPE ${plainNumber(set.target_rpe)}`

  return [[amount, load].filter(Boolean).join(" at "), rpe].filter(Boolean).join(", ")
}

export function parseNumber(text, { decimals = 2, bodyweight = false } = {}) {
  const typed = text.trim()
  if (!typed) return null
  if (bodyweight && /^bw$/i.test(typed)) return 0

  const plain = typed.replace(/\s/g, "").replace(/[−–]/, "-").replace(",", ".")
  if (!/^[+-]?(\d+\.?\d*|\.\d+)$/.test(plain)) return typed

  return Math.round(Number(plain) * 10 ** decimals) / 10 ** decimals
}
