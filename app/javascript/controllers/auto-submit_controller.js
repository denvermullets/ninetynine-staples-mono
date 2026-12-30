import { Controller } from "@hotwired/stimulus";

// Connects to data-controller="auto-submit"
// Submits the form it sits on, so a GET filter form can apply on change without a button.
// requestSubmit rather than submit() so Turbo sees the submission and drives the frame.
export default class extends Controller {
  static values = { delay: { type: Number, default: 250 } };

  disconnect() {
    clearTimeout(this.timer);
  }

  // for a text field: waits for a pause in the typing
  debounced() {
    clearTimeout(this.timer);
    this.timer = setTimeout(() => this.submit(), this.delayValue);
  }

  submit() {
    clearTimeout(this.timer);
    this.element.requestSubmit();
  }
}
