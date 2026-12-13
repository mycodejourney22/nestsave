import { Controller } from "@hotwired/stimulus"

// Self-assessment form: live self-score average, how much of this section is
// answered, and what's still needed here before submitting. The form works
// without it: the server shows the same "still needed" list on the last step.
export default class extends Controller {
  static targets = ["score", "average", "required", "missing", "progress"]

  connect() {
    this.update()
  }

  update() {
    this.updateAverage()
    this.updateMissing()
  }

  updateAverage() {
    if (!this.hasAverageTarget) return
    const values = this.scoreTargets.filter((i) => i.checked).map((i) => Number(i.value))
    this.averageTarget.textContent = values.length
      ? (values.reduce((a, b) => a + b, 0) / values.length).toFixed(1)
      : "—"
  }

  updateMissing() {
    const missing = this.requiredTargets.filter((el) => !this.answered(el)).map((el) => el.dataset.label)
    const total = this.requiredTargets.length

    if (this.hasProgressTarget) {
      this.progressTarget.textContent = total ? `${total - missing.length} of ${total} required answers on this page` : ""
    }
    if (!this.hasMissingTarget) return
    this.missingTarget.classList.toggle("hidden", missing.length === 0)
    this.missingTarget.replaceChildren()
    if (missing.length === 0) return
    const intro = document.createElement("p")
    intro.className = "font-medium"
    intro.textContent = "Still needed on this page before you can submit:"
    const list = document.createElement("ul")
    list.className = "list-disc ml-5 mt-1"
    missing.forEach((label) => {
      const li = document.createElement("li")
      li.textContent = label
      list.appendChild(li)
    })
    this.missingTarget.append(intro, list)
  }

  // A required block is answered when a radio inside it is checked, or its
  // text box / select has a value.
  answered(el) {
    const radios = el.querySelectorAll("input[type=radio]")
    if (radios.length) return Array.from(radios).some((r) => r.checked)
    const field = el.querySelector("textarea, select, input[type=text]")
    return field ? field.value.trim() !== "" : true
  }
}
