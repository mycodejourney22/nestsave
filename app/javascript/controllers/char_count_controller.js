import { Controller } from "@hotwired/stimulus"

// Live character count: "42 / 280".
export default class extends Controller {
  static targets = ["input", "count"]
  static values = { max: Number }

  connect() { this.update() }

  update() {
    const n = this.inputTarget.value.length
    this.countTarget.textContent = `${n} / ${this.maxValue}`
    this.countTarget.classList.toggle("text-red-600", n > this.maxValue)
  }
}
