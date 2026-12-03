import { Controller } from "@hotwired/stimulus"

// Candidate page "Stage" card: show the reason and email fields only for Unsuccessful.
export default class extends Controller {
  static targets = ["select", "unsuccessful", "reason"]

  connect() { this.toggle() }

  toggle() {
    const on = this.selectTarget.value === "unsuccessful"
    this.unsuccessfulTargets.forEach((el) => el.classList.toggle("hidden", !on))
    if (this.hasReasonTarget) this.reasonTarget.required = on
  }
}
