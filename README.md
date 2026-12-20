# Ninetynine Staples

Ninetynine Staples is a web app for Magic: The Gathering players to track the cards they own, build Commander decks from them, trade with other players, and follow what their collection is worth.

The name comes from Commander, the format it focuses on: a 100-card deck is one commander plus 99 other cards, and "staples" are the cards that show up in deck after deck.

## The problem

A long-time player can own thousands of cards spread across binders, boxes and decks. Most tools handle one part of that: a price tracker, a deck builder or a trade list. Ninetynine Staples keeps them on one inventory, so it can answer questions that cross those lines:

- Which decks could I build from cards I already own?
- Which binder is this card in, or is it already in another deck?
- What changed in value this week, and what is worth selling?
- Who has the cards I want, and what could I offer for them?

## Features

### Collection
- Multiple collections per user, each public, unlisted (link only) or private
- Separate counts for regular, foil and proxy (stand-in) copies
- Add cards by browsing sets, bulk editing, CSV import, or scanning with a phone camera
- CSV export that can be imported back in
- Advanced search by color, type, rules text, price, ownership and more

### Value and analytics
- Daily price updates, with price history per card and value history per collection
- Dashboards for set completion, colors, rarity, card roles and top cards
- Price movers: what went up or down, by day or week
- Sell list: owned cards that Card Kingdom is buying, with cash and store credit payouts
- In-app price alerts for a single card or a whole collection

### Deck building
- Build from owned cards, with a view of which collection each copy comes from
- Plan a deck with cards you don't own yet, then finalize it when ready
- Card suggestions, and replacements that fill the same role in the deck
- Combo detection through Commander Spellbook
- Automatic bracket (power level) detection, with rules admins can edit
- Side-by-side deck comparison, including pasted decklists
- Official preconstructed decks, importable into a collection

### Commander discovery
- Commanders ranked by how much of a deck the user's collection could already fill
- Filters for popularity, so lesser-known commanders are easy to find
- One click to start a new deck from a commander

### Trading and community
- Want lists, including import from a pasted decklist
- Matching between want lists and other players' trade lists
- Trade proposals with counter-offers, price totals for each side and a full timeline
- Following other players, and in-app notifications

Trades are a record of an agreement. The app does not handle payment or shipping, or move cards between collections.

### Game tracking
- Log Commander games with result, turn count, win condition and opponents
- Win rates by deck, opponent and bracket

## How it works

The app is a single Rails application (a monolith). It renders its pages on the server and uses small amounts of JavaScript for interactivity. Card data is copied into the app's own database on a schedule, so browsing and search don't depend on outside services.

| Area | Technology |
| --- | --- |
| Application | Ruby on Rails 8.1 |
| Interface | Hotwire (Turbo and Stimulus), Tailwind CSS 4 |
| Data | PostgreSQL |
| Background jobs | Solid Queue, backed by PostgreSQL |
| Quality checks | RSpec tests, RuboCop linting, and security scans on every pull request |

### Where the data comes from

| Source | What it provides | Refreshed |
| --- | --- | --- |
| [MTGJSON](https://mtgjson.com) | Prices (TCGplayer retail, Card Kingdom buylist) | Daily |
| [MTGJSON](https://mtgjson.com) | Sets, cards and preconstructed decks | Weekly |
| [Scryfall](https://scryfall.com) | Community tags describing what each card does | Daily |
| [Commander Spellbook](https://commanderspellbook.com) | Card combos | On request |

## Documentation

See the [development guide](docs/development.md) for local setup, background jobs and code layout.

## License

Copyright © 2024-2026 denvermullets. Licensed under the [GNU Affero General Public License v3.0](LICENSE) only (`AGPL-3.0-only`).

You are free to use, change and share the code. If you distribute it, or let people use a modified version over a network, you must offer them its source under the same license.

Ninetynine Staples is unofficial Fan Content permitted under the [Fan Content Policy](https://company.wizards.com/en/legal/fancontentpolicy). Not approved/endorsed by Wizards. Portions of the materials used are property of Wizards of the Coast. ©Wizards of the Coast LLC. Those materials are not covered by the AGPL.
