import { Controller } from "@hotwired/stimulus"

// Rewrites a <time datetime="..."> in the viewer's own time zone, e.g. "29 Dec, 14:05",
// or "29 Dec 2026, 14:05" with the year value set.
// The server renders the company's zone as the no-JavaScript fallback.
export default class extends Controller {
  static values = { year: Boolean }

  connect() {
    const time = new Date(this.element.dateTime)
    if (isNaN(time)) return

    const month = time.toLocaleString("en-US", { month: "short" })
    const pad = (n) => String(n).padStart(2, "0")
    const year = this.yearValue ? ` ${time.getFullYear()}` : ""
    this.element.textContent = `${time.getDate()} ${month}${year}, ${pad(time.getHours())}:${pad(time.getMinutes())}`
  }
}
