import { Controller } from "@hotwired/stimulus"

// Job opening form: "All studios" ticks and locks every studio box;
// unticking it gives back the boxes as they were.
export default class extends Controller {
  static targets = ["all", "studio"]

  connect() {
    this.saved = this.studioTargets.map((box) => box.checked)
    this.toggle()
  }

  toggle() {
    const all = this.allTarget.checked
    this.studioTargets.forEach((box, i) => {
      if (all && !box.disabled) this.saved[i] = box.checked
      box.checked = all ? true : this.saved[i]
      box.disabled = all
    })
  }
}
