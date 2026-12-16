import { Controller } from "@hotwired/stimulus";

// Connects to data-controller="oracle-tag-autocomplete"
//
// Fills the add-tag field's <datalist> from /oracle_tags/search. Options are built with textContent and
// value, never innerHTML, so tag labels (which users write) are never parsed as markup.
export default class extends Controller {
  static targets = ["options"];
  static values = {
    url: String,
    minChars: { type: Number, default: 2 },
  };

  connect() {
    this.debounceTimer = null;
    this.lastQuery = null;
  }

  disconnect() {
    clearTimeout(this.debounceTimer);
    this.abortController?.abort();
  }

  search(event) {
    clearTimeout(this.debounceTimer);
    const query = event.target.value.trim();

    if (query.length < this.minCharsValue) {
      this.optionsTarget.replaceChildren();
      this.lastQuery = null;
      return;
    }

    this.debounceTimer = setTimeout(() => this.fetchTags(query), 200);
  }

  async fetchTags(query) {
    if (query === this.lastQuery) return;
    this.lastQuery = query;

    this.abortController?.abort();
    this.abortController = new AbortController();

    try {
      const response = await fetch(
        `${this.urlValue}?q=${encodeURIComponent(query)}`,
        {
          headers: { Accept: "application/json" },
          signal: this.abortController.signal,
        }
      );
      if (!response.ok) return;

      this.render(await response.json());
    } catch (error) {
      if (error.name !== "AbortError") {
        console.error("Tag search failed:", error);
      }
    }
  }

  render(tags) {
    const options = tags.map(({ slug, label }) => {
      const option = document.createElement("option");
      option.value = slug;
      // the slug is what gets submitted; the label is shown beside it when they differ
      if (label !== slug.replaceAll("-", " ")) option.textContent = label;
      return option;
    });

    this.optionsTarget.replaceChildren(...options);
  }
}
