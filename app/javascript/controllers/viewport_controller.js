import { Controller } from "@hotwired/stimulus";
import { writeViewportCookie } from "controllers/viewport_cookie";

// Keeps the viewport_width cookie current on every page, so the first request for a card list
// already knows which layout to render
export default class extends Controller {
  connect() {
    writeViewportCookie();
    this.onResize = () => {
      clearTimeout(this.timer);
      this.timer = setTimeout(writeViewportCookie, 150);
    };
    window.addEventListener("resize", this.onResize);
  }

  disconnect() {
    clearTimeout(this.timer);
    window.removeEventListener("resize", this.onResize);
  }
}
