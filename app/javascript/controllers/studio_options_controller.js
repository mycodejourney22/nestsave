import { Controller } from "@hotwired/stimulus"

// "Add a CV": the Studio list follows the chosen job opening. Each opening
// <option> carries its studios as data-studios='[["Name","id"], ...]'.
// Hidden when the opening has one studio (or none); the server fills that in.
export default class extends Controller {
  static targets = ["opening", "studio", "wrapper"]

  connect() { this.update() }

  update() {
    const option = this.openingTarget.selectedOptions[0]
    const studios = JSON.parse(option?.dataset.studios || "[]")
    const current = this.studioTarget.value || this.studioTarget.dataset.selected

    this.studioTarget.replaceChildren(new Option("Choose a studio", ""))
    studios.forEach(([name, id]) => this.studioTarget.add(new Option(name, id, false, id === current)))

    const show = studios.length > 1
    this.wrapperTarget.hidden = !show
    this.studioTarget.disabled = !show
    this.studioTarget.required = show
  }
}
