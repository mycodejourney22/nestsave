import { Controller } from "@hotwired/stimulus"

// "More" menu as a <select>. Each option carries data-url and data-method
// (get by default) and an optional data-confirm.
export default class extends Controller {
  // The <select> is hidden until JS runs; the <noscript> links cover no-JS.
  connect() {
    this.element.querySelector("select")?.classList.remove("hidden")
  }

  run(event) {
    const select = event.target
    const option = select.selectedOptions[0]
    select.selectedIndex = 0
    if (!option?.dataset.url) return
    if (option.dataset.confirm && !window.confirm(option.dataset.confirm)) return

    const method = (option.dataset.method || "get").toLowerCase()
    if (method === "get") {
      if (option.dataset.target === "_blank") { window.open(option.dataset.url, "_blank"); return }
      window.Turbo ? window.Turbo.visit(option.dataset.url) : (window.location = option.dataset.url)
      return
    }

    const form = document.createElement("form")
    form.method = "post"
    form.action = option.dataset.url
    form.style.display = "none"
    const token = document.querySelector('meta[name="csrf-token"]')?.content
    form.innerHTML = `<input type="hidden" name="_method" value="${method}">` +
      (token ? `<input type="hidden" name="authenticity_token" value="${token}">` : "")
    document.body.appendChild(form)
    form.requestSubmit()
  }
}
