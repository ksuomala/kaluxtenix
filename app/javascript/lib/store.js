// localStorage, or memory for what it refuses: it can be full, or blocked by the browser's settings.
const memory = new Map()

export const store = {
  get(key) {
    return memory.get(key) ?? attempt(() => localStorage.getItem(key)) ?? null
  },

  set(key, value) {
    memory.delete(key)
    try {
      localStorage.setItem(key, value)
    } catch {
      memory.set(key, value)
    }
  },

  remove(key) {
    memory.delete(key)
    attempt(() => localStorage.removeItem(key))
  },

  keys(prefix) {
    const stored = attempt(() => Object.keys(localStorage)) ?? []
    return [...new Set([...stored, ...memory.keys()])].filter((key) => key.startsWith(prefix))
  },

  survivesReload(key) {
    return !memory.has(key)
  }
}

function attempt(callback) {
  try {
    return callback()
  } catch {
    return null
  }
}
