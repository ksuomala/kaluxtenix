// Resolves to the value of the chosen button, or "" when the dialog is dismissed.
export function ask(title, text, choices) {
  const dialog = document.createElement("dialog")
  const form = document.createElement("form")
  const heading = document.createElement("h2")
  const paragraph = document.createElement("p")

  heading.id = "ask-title"
  heading.textContent = title
  paragraph.textContent = text
  form.method = "dialog"
  form.append(heading, paragraph, ...choices.map(button))
  dialog.className = "ask"
  dialog.setAttribute("aria-labelledby", heading.id)
  dialog.append(form)
  document.body.append(dialog)
  dialog.showModal()

  return new Promise((resolve) => {
    dialog.addEventListener("close", () => {
      dialog.remove()
      resolve(dialog.returnValue)
    })
  })
}

function button({ label, value, primary = false, focus = false }) {
  const element = document.createElement("button")
  element.className = primary ? "button button-primary" : "button"
  element.value = value
  element.textContent = label
  element.autofocus = focus
  return element
}
