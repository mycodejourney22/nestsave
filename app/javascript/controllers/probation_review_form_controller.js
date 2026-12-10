import { Controller } from "@hotwired/stimulus"

// Probation review form: live average, "Concerns" optional/required hint, and
// the extension months shown only when recommending an extension.
// The form works without JS: everything is rendered by the server.
export default class extends Controller {
  static targets = ["rating", "average", "progress", "concernsHint", "recommendation", "extension"]

  connect() {
    this.update()
  }

  update() {
    const values = this.ratingTargets.filter((i) => i.checked).map((i) => Number(i.value))
    if (this.hasAverageTarget) {
      this.averageTarget.textContent = values.length
        ? (values.reduce((a, b) => a + b, 0) / values.length).toFixed(1)
        : "—"
    }

    const progress = this.progressTargets.find((i) => i.checked)?.value
    if (this.hasConcernsHintTarget) {
      this.concernsHintTarget.textContent = progress && progress !== "on_track" ? "(required)" : "(optional)"
    }

    const recommendation = this.recommendationTargets.find((i) => i.checked)?.value
    if (this.hasExtensionTarget) this.extensionTarget.classList.toggle("hidden", recommendation !== "extend")
  }
}
