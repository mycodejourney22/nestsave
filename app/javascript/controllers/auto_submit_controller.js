import { Controller } from "@hotwired/stimulus"

// Submits the surrounding form when a select changes (board "Move to…").
// If the chosen option has data-redirect, go there instead (e.g. Unsuccessful
// needs a reason, so it opens the candidate page).
export default class extends Controller {
  submit(event) {
    const option = event.target.selectedOptions?.[0]
    if (!option || option.value === "") return
    if (option.dataset.redirect) {
      window.Turbo ? window.Turbo.visit(option.dataset.redirect) : (window.location = option.dataset.redirect)
      return
    }
    this.element.requestSubmit()
  }
}
