export const TIMEOUT = 15_000

export function sendJSON(method, url, body, headers = {}) {
  return fetch(url, {
    method,
    headers: {
      "Content-Type": "application/json",
      Accept: "application/json",
      "X-CSRF-Token": meta("csrf-token"),
      "X-User": meta("user"),
      ...headers
    },
    body: JSON.stringify(body),
    signal: AbortSignal.timeout(TIMEOUT)
  })
}

export function meta(name) {
  return document.querySelector(`meta[name=${name}]`)?.content ?? ""
}
