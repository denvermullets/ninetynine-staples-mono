import { Controller } from "@hotwired/stimulus";

const ON_CLASSES = ["bg-highlight", "text-nine-white"];
const OFF_CLASSES = ["bg-background", "text-grey-text", "hover:bg-menu"];

// Connects to data-controller="commander-filter"
// Each button flips one "true" param, named by its data-commander-filter-param-param.
export default class extends Controller {
  toggle(event) {
    event.preventDefault();
    const button = event.currentTarget;
    const param = event.params.param;
    const currentParams = new URLSearchParams(window.location.search);
    const isOn = currentParams.get(param) === "true";

    if (isOn) {
      currentParams.delete(param);
      button.classList.remove(...ON_CLASSES);
      button.classList.add(...OFF_CLASSES);
    } else {
      currentParams.set(param, "true");
      button.classList.remove(...OFF_CLASSES);
      button.classList.add(...ON_CLASSES);
    }
    button.setAttribute("aria-pressed", String(!isOn));

    // a different result set starts back on the first page
    currentParams.delete("page");
    const queryString = currentParams.toString();
    const fetchUrl = `/load_commanders${queryString ? `?${queryString}` : ""}`;

    fetch(fetchUrl, {
      method: "GET",
      headers: {
        Accept: "text/vnd.turbo-stream.html",
      },
    })
      .then((response) => response.text())
      .then((html) => {
        Turbo.renderStreamMessage(html);

        const pushUrl = `/commanders${queryString ? `?${queryString}` : ""}`;
        history.pushState(null, "", pushUrl);
      });
  }
}
