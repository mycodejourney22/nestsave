import { Controller } from "@hotwired/stimulus"

// "Add a CV": on email blur, ask the server whether we already have this person.
export default class extends Controller {
  static targets = ["email", "notice", "message"]
  static values = { url: String }

  async check() {
    const email = this.emailTarget.value.trim()
    if (!email.includes("@")) { this.hide(); return }

    const url = new URL(this.urlValue, window.location.origin)
    url.searchParams.set("email", email)
    try {
      const response = await fetch(url, { headers: { Accept: "application/json" }, credentials: "same-origin" })
      if (!response.ok) return this.hide()
      const data = await response.json()
      if (data.exists) {
        this.messageTarget.textContent = data.message
        this.noticeTarget.classList.remove("hidden")
      } else {
        this.hide()
      }
    } catch (_) {
      this.hide()
    }
  }

  hide() { this.noticeTarget.classList.add("hidden") }
}
