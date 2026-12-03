import { Controller } from "@hotwired/stimulus"

// "Open until filled" clears and disables the closing date.
export default class extends Controller {
  static targets = ["checkbox", "date"]

  connect() { this.toggle() }

  toggle() {
    const on = this.checkboxTarget.checked
    if (on) this.dateTarget.value = ""
    this.dateTarget.disabled = on
    this.dateTarget.classList.toggle("bg-gray-100", on)
  }
}
