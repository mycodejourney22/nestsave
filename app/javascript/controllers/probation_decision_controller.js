import { Controller } from "@hotwired/stimulus"

// Probation decision panel: shows one outcome's form at a time and previews
// the new end date for an extension. Without JS every form is shown.
export default class extends Controller {
  static targets = ["picker", "section", "heading", "endDate", "adds", "extendButton", "optionDate"]
  static values  = { outcome: String }

  connect() {
    this.pickerTarget.classList.remove("hidden")
    this.headingTargets.forEach((h) => h.classList.add("hidden"))
    this.optionDateTargets.forEach((d) => d.classList.add("hidden"))
    this.show(this.outcomeValue)
    const checked = this.element.querySelector("input[name=months]:checked")
    if (checked) this.update(checked)
  }

  choose(event) {
    this.show(event.target.value)
  }

  preview(event) {
    this.update(event.target)
  }

  show(outcome) {
    this.sectionTargets.forEach((s) => s.classList.toggle("hidden", s.dataset.outcome !== outcome))
  }

  update(input) {
    if (this.hasEndDateTarget) this.endDateTarget.textContent = input.dataset.endDate
    if (this.hasAddsTarget) this.addsTarget.textContent = input.dataset.adds
    if (this.hasExtendButtonTarget) this.extendButtonTarget.value = `Extend to ${input.dataset.endDate}`
  }
}
