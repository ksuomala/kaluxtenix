let guard = null

// Listeners on window run in the order they were added, so this file has to load before Turbo to stop its own.
addEventListener("popstate", (event) => guard?.(event))

export function guardHistory(callback) {
  guard = callback
  return () => { if (guard === callback) guard = null }
}
