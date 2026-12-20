import { Controller } from "@hotwired/stimulus";

export default class extends Controller {
  static targets = ["combo", "filterBtn", "empty"];
  static values = { filter: { type: String, default: "all" } };

  filter(event) {
    const value = event.currentTarget.dataset.filter;
    this.filterValue = value;
    this.applyFilter();
    this.updateFilterButtons();
  }

  // the chevron turns off the button's aria-expanded
  toggle(event) {
    const button = event.currentTarget;
    const body = button
      .closest("[data-combo-type]")
      .querySelector("[data-combo-body]");

    const closed = body.classList.toggle("hidden");
    button.setAttribute("aria-expanded", String(!closed));
  }

  toggleCard(event) {
    event.stopPropagation();
    const img = event.currentTarget;
    const isDesktop = window.matchMedia("(min-width: 768px)").matches;

    // Mobile: w-24 (small) <-> w-56 (large)
    // Desktop: md:w-56 (large default) <-> shrink to w-24 then back
    if (isDesktop) {
      if (img.classList.contains("md:w-56")) {
        img.classList.remove("md:w-56");
        img.classList.add("md:w-24");
      } else {
        img.classList.remove("md:w-24");
        img.classList.add("md:w-56");
      }
    } else {
      if (img.classList.contains("w-24")) {
        img.classList.remove("w-24");
        img.classList.add("w-56");
      } else {
        img.classList.remove("w-56");
        img.classList.add("w-24");
      }
    }
  }

  applyFilter() {
    const type = { complete: "included", missing: "almost_included" }[
      this.filterValue
    ];
    let visible = 0;

    this.comboTargets.forEach((el) => {
      const show = !type || el.dataset.comboType === type;
      el.classList.toggle("hidden", !show);
      if (show) visible += 1;
    });

    this.emptyTarget.classList.toggle("hidden", visible > 0);
  }

  updateFilterButtons() {
    this.filterBtnTargets.forEach((btn) => {
      btn.setAttribute(
        "aria-pressed",
        String(btn.dataset.filter === this.filterValue),
      );
    });
  }
}
