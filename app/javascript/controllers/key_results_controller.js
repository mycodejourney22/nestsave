import { Controller } from "@hotwired/stimulus"

// Objective form: add / remove key result rows, hide the value fields for
// milestones, and only offer company objectives from the chosen period.
// Without JS the form still works: spare rows are shown and removal is a checkbox.
export default class extends Controller {
  static targets = ["row", "add", "period", "parent"]
  static values  = { max: Number }

  connect() {
    // Show one blank row at a time; the rest come back with "+ Add key result".
    const blanks = this.rowTargets.filter((r) => r.dataset.blank === "true" && !r.classList.contains("hidden"))
    const filled = this.rowTargets.length - this.rowTargets.filter((r) => r.dataset.blank === "true").length
    blanks.slice(filled > 0 ? 0 : 1).forEach((r) => r.classList.add("hidden"))
    this.rowTargets.forEach((r) => {
      const label = r.querySelector("[data-remove-label]")
      if (label) label.querySelector("input").classList.add("sr-only")
      if (label) label.classList.add("cursor-pointer", "hover:text-red-600")
    })
    this.addTarget.classList.remove("hidden")
    this.filterParents()
    this.refresh()
  }

  add() {
    const next = this.rowTargets.find((r) => r.classList.contains("hidden") && !this.removed(r))
    if (next) {
      next.classList.remove("hidden")
      next.querySelector("input[type=text]")?.focus()
    }
    this.refresh()
  }

  remove(event) {
    const row = event.target.closest("[data-key-results-target=row]")
    if (row.dataset.blank === "true") {
      row.querySelectorAll("input[type=text]").forEach((i) => (i.value = ""))
      event.target.checked = false
    }
    row.classList.add("hidden")
    this.refresh()
  }

  toggleValues(event) {
    const row = event.target.closest("[data-key-results-target=row]")
    const milestone = event.target.value === "milestone"
    row.querySelector("[data-values]").classList.toggle("hidden", milestone)
    row.querySelector("[data-milestone-hint]").classList.toggle("hidden", !milestone)
  }

  filterParents() {
    if (!this.hasParentTarget || !this.hasPeriodTarget) return
    const period = this.periodTarget.value
    Array.from(this.parentTarget.options).forEach((option) => {
      if (!option.dataset.period) return
      const match = option.dataset.period === period
      option.hidden = !match
      option.disabled = !match
      if (!match && option.selected) this.parentTarget.value = ""
    })
  }

  removed(row) {
    return row.querySelector("input[name$='[_destroy]']")?.checked
  }

  refresh() {
    const visible = this.rowTargets.filter((r) => !r.classList.contains("hidden")).length
    this.addTarget.classList.toggle("hidden", visible >= this.maxValue)
  }
}
