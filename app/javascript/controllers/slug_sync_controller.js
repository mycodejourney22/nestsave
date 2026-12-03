import { Controller } from "@hotwired/stimulus"

// Fills the careers-page slug from the job title as you type, until HR edits
// the slug by hand. Does nothing once the slug is locked (readonly).
export default class extends Controller {
  static targets = ["title", "slug"]

  connect() {
    this.edited = this.slugTarget.value !== "" && this.slugTarget.value !== this.slugify(this.titleTarget.value)
  }

  fromTitle() {
    if (this.edited || this.slugTarget.readOnly) return
    this.slugTarget.value = this.slugify(this.titleTarget.value)
  }

  manual() { this.edited = true }

  slugify(text) {
    return text.toLowerCase().trim().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "")
  }
}
