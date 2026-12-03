import { Controller } from "@hotwired/stimulus"

// Copies a value to the clipboard and briefly changes the button label.
// <button data-controller="clipboard" data-clipboard-text-value="…" data-action="clipboard#copy">
export default class extends Controller {
  static values = { text: String, done: { type: String, default: "Copied" } }

  copy(event) {
    event.preventDefault()
    const original = this.element.textContent
    navigator.clipboard.writeText(this.textValue).then(() => {
      this.element.textContent = this.doneValue
      setTimeout(() => { this.element.textContent = original }, 1500)
    })
  }
}
