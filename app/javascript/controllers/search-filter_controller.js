import { Controller } from "@hotwired/stimulus";

// Connects to data-controller="search-filter"
export default class extends Controller {
  static targets = ["form", "exactColorButton", "searchInput"];

  connect() {
    this.boundHandleShortcut = this.handleShortcut.bind(this);
    document.addEventListener("keydown", this.boundHandleShortcut);
  }

  disconnect() {
    document.removeEventListener("keydown", this.boundHandleShortcut);
  }

  // drops the search in flight, if any - a newer one replaces it, or a filter is still changing
  abortPending() {
    this.pendingRequest?.abort();
    this.pendingRequest = null;
  }

  // "/" jumps focus into the card search field
  handleShortcut(event) {
    if (event.key !== "/") return;
    if (event.metaKey || event.ctrlKey || event.altKey) return;
    if (!this.hasSearchInputTarget) return;

    // don't hijack typing, and don't steal focus out of an open modal
    const active = document.activeElement;
    if (active && (active.isContentEditable || ["INPUT", "TEXTAREA", "SELECT"].includes(active.tagName))) {
      return;
    }
    if (document.querySelector("dialog[open]")) return;

    event.preventDefault(); // otherwise "/" lands in the field
    this.searchInputTarget.focus();
  }

  toggleExactColor(event) {
    this.toggleFlag(event, "exact_color_match");
  }

  // /commanders only: keep commanders that pair up to the selected colors
  togglePartner(event) {
    this.toggleFlag(event, "partner");
  }

  // flips a "true"/"false" hidden field, restyles the button and resubmits
  toggleFlag(event, name) {
    event.preventDefault();
    const button = event.currentTarget;

    let hiddenField = this.formTarget.querySelector(`input[name="${name}"]`);
    if (!hiddenField) {
      hiddenField = document.createElement("input");
      hiddenField.type = "hidden";
      hiddenField.name = name;
      this.formTarget.appendChild(hiddenField);
    }

    const newValue = hiddenField.value === "true" ? "false" : "true";
    hiddenField.value = newValue;

    if (newValue === "true") {
      button.classList.remove("bg-background", "text-grey-text", "hover:bg-menu");
      button.classList.add("bg-highlight", "text-nine-white");
    } else {
      button.classList.remove("bg-highlight", "text-nine-white");
      button.classList.add("bg-background", "text-grey-text", "hover:bg-menu");
    }

    this.formTarget.requestSubmit();
  }

  setPriceFilter(event) {
    event.preventDefault();
    const button = event.currentTarget;
    const value = button.dataset.value;

    // Update or create hidden field for valuable_only
    let hiddenField = this.formTarget.querySelector('input[name="valuable_only"]');
    if (!hiddenField) {
      hiddenField = document.createElement("input");
      hiddenField.type = "hidden";
      hiddenField.name = "valuable_only";
      this.formTarget.appendChild(hiddenField);
    }
    hiddenField.value = value;

    // Update button styles
    const buttons = button.parentElement.querySelectorAll("button");
    buttons.forEach((btn) => {
      if (btn === button) {
        btn.classList.remove("bg-background", "text-grey-text", "hover:bg-menu");
        btn.classList.add("bg-highlight", "text-nine-white");
      } else {
        btn.classList.remove("bg-highlight", "text-nine-white");
        btn.classList.add("bg-background", "text-grey-text", "hover:bg-menu");
      }
    });

    // Submit the form
    this.formTarget.requestSubmit();
  }

  submitForm() {
    this.formTarget.requestSubmit();
  }

  submit(event) {
    event.preventDefault();

    const currentParams = new URLSearchParams(window.location.search);
    const formData = new FormData(this.formTarget);

    formData.forEach((value, key) => {
      if (key.endsWith("[]")) {
        // prevent duplicates
        if (!currentParams.getAll(key).includes(value)) {
          currentParams.append(key, value);
        }
      } else {
        currentParams.set(key, value);
      }
    });

    const queryString = currentParams.toString();
    const actionUrl = this.formTarget.action.split("?")[0];
    const newUrl = `${actionUrl}?${queryString}`;

    // only the latest search may land - an older, slower response arriving after it would put
    // stale rows (and a stale form) back on the page
    this.abortPending();
    const request = new AbortController();
    this.pendingRequest = request;

    fetch(newUrl, {
      method: "GET",
      headers: {
        Accept: "text/vnd.turbo-stream.html",
      },
      signal: request.signal,
    })
      .then((response) => response.text().then((html) => ({ ok: response.ok, html })))
      .then(({ ok, html }) => {
        // an error response is a toast stream - inserting it anywhere runs it, and
        // leaving table-container alone keeps the results the user already had
        if (!ok) {
          document.body.insertAdjacentHTML("beforeend", html);
          return;
        }

        document.querySelector("[id='table-container']").innerHTML = html;

        const usernameValue = currentParams.get("username");
        const collectionId = currentParams.get("collection_id");
        const isCommandersPage = window.location.pathname.includes("/commanders");

        const queryString = new URLSearchParams({
          ...(currentParams.get("code") && { code: currentParams.get("code") }),
          ...(currentParams.get("search") && { search: currentParams.get("search") }),
          ...(currentParams.getAll("rarity[]").length && {
            "rarity[]": currentParams.getAll("rarity[]"),
          }),
          ...(currentParams.getAll("mana[]").length && {
            "mana[]": currentParams.getAll("mana[]"),
          }),
          ...(currentParams.get("valuable_only") && {
            valuable_only: currentParams.get("valuable_only"),
          }),
          ...(currentParams.get("price_change_range") && {
            price_change_range: currentParams.get("price_change_range"),
          }),
          ...(currentParams.get("owned_only") && {
            owned_only: currentParams.get("owned_only"),
          }),
          ...(currentParams.get("exact_color_match") === "true" && {
            exact_color_match: "true",
          }),
          ...(currentParams.get("partner") === "true" && {
            partner: "true",
          }),
          ...(currentParams.get("want_to_build") === "true" && {
            want_to_build: "true",
          }),
          ...(currentParams.get("hide_proxies") === "false" && {
            hide_proxies: "false",
          }),
          ...(currentParams.get("sort") && { sort: currentParams.get("sort") }),
          ...(currentParams.get("direction") && { direction: currentParams.get("direction") }),
        }).toString();

        let basePath;
        if (isCommandersPage) {
          basePath = `/commanders`;
        } else if (usernameValue) {
          basePath = `/collections/${usernameValue}`;
        } else {
          basePath = `/boxsets`;
        }
        const fullBasePath = collectionId ? `${basePath}/${collectionId}` : basePath;
        const pushUrl = `${window.location.origin}${fullBasePath}${
          queryString ? `?${queryString}` : ""
        }`;

        history.pushState(null, "", pushUrl);
      })
      .catch((error) => {
        // a superseded search is expected, not a failure
        if (error.name !== "AbortError") throw error;
      })
      .finally(() => {
        if (this.pendingRequest === request) this.pendingRequest = null;
      });
  }
}
