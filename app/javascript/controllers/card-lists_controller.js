import { Controller } from "@hotwired/stimulus";
import { viewportCookieSaved, writeViewportCookie } from "controllers/viewport_cookie";

// Wraps a page's mobile card list and desktop table when the server rendered only one of them.
// If the viewport is (or becomes) on the other side of the breakpoint, the list it needs was
// never sent, so reload the page for it.
export default class extends Controller {
  static values = { breakpoint: Number, rendered: String };

  connect() {
    this.onResize = () => {
      clearTimeout(this.timer);
      this.timer = setTimeout(() => this.reloadIfMissing(), 150);
    };
    window.addEventListener("resize", this.onResize);
    this.reloadIfMissing();
  }

  disconnect() {
    clearTimeout(this.timer);
    window.removeEventListener("resize", this.onResize);
  }

  reloadIfMissing() {
    if (this.renderedValue === "both" || this.renderedValue === this.currentLayout) return;

    writeViewportCookie();
    // without the cookie the server can't render the other list either, and would loop
    if (!viewportCookieSaved()) return;

    window.removeEventListener("resize", this.onResize);
    Turbo.visit(window.location.href, { action: "replace" });
  }

  get currentLayout() {
    return window.innerWidth >= this.breakpointValue ? "desktop" : "mobile";
  }
}
