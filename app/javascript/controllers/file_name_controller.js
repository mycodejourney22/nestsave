import { Controller } from "@hotwired/stimulus"

// File upload: show the chosen file's name (and size) after selection.
export default class extends Controller {
  static targets = ["input", "name", "size", "empty", "chosen"]

  show() {
    const file = this.inputTarget.files[0]
    if (!file) return
    if (this.hasNameTarget) this.nameTarget.textContent = file.name
    if (this.hasSizeTarget) {
      const kb = file.size / 1024
      this.sizeTarget.textContent = kb > 1024 ? `${(kb / 1024).toFixed(1)} MB` : `${Math.max(1, Math.round(kb))} KB`
    }
    if (this.hasEmptyTarget) this.emptyTarget.classList.add("hidden")
    if (this.hasChosenTarget) this.chosenTarget.classList.remove("hidden")
  }

  replace(event) {
    event.preventDefault()
    this.inputTarget.click()
  }
}
