import { Controller } from "@hotwired/stimulus"

// Performance review form: live overall score, and show/hide the
// "Training needed in" field and the exit-process warning.
export default class extends Controller {
  static targets = ["score", "overall", "recommendation", "training", "exitWarning"]

  connect() {
    this.update()
  }

  update() {
    const values = this.scoreTargets.filter((i) => i.checked).map((i) => Number(i.value))
    if (this.hasOverallTarget) {
      this.overallTarget.textContent = values.length
        ? (values.reduce((a, b) => a + b, 0) / values.length).toFixed(1)
        : "—"
    }

    const chosen = this.recommendationTargets.find((i) => i.checked)?.value
    if (this.hasTrainingTarget) this.trainingTarget.classList.toggle("hidden", chosen !== "train")
    if (this.hasExitWarningTarget) this.exitWarningTarget.classList.toggle("hidden", chosen !== "exit_process")
  }
}
