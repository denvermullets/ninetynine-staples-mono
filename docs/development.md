# Development guide

## Prerequisites

- Ruby (version in [`.ruby-version`](../.ruby-version))
- PostgreSQL
- Node.js and Yarn (ERB linting and git hooks only)

## Setup

1. Clone the repository

```bash
git clone https://github.com/denvermullets/ninetynine-staples-mono.git
cd ninetynine-staples-mono
```

2. Install dependencies

```bash
bundle install
yarn install
```

3. Set up the database

**Important:** Solid Queue loads schema first instead of migrations, so run:

```bash
bin/rails db:prepare
```

Then run migrations:

```bash
bin/rails db:migrate:primary
```

To rollback:

```bash
bin/rails db:rollback:primary
```

4. Start the server

```bash
bin/dev
```

5. Start background jobs (separate terminal)

```bash
bin/jobs
```

The application will be available at `http://localhost:3000`.

## Development seeds

`bin/rails db:seed` (development only, never production) creates three bot users for the game client's `bin/net-bot`: `net-bot-1`..`net-bot-3`, each with an API token and a Commander precon imported as a deck (so Commander precons must be ingested first; without them the users and tokens are still created). It is idempotent. Raw tokens are never stored, so each is printed once, on the run that issues it. To get a new one, run `User.find_by(username: 'net-bot-1').api_tokens.revoke_all!` in the console and seed again. Logic: `DevSeeds::NetBots`.

## Background jobs

The app uses Solid Queue for background processing (card data syncing, price updates, value history recording). Jobs are managed through Mission Control at `/jobs`. The production schedule is in [`config/recurring.yml`](../config/recurring.yml).

## Project structure

```
app/
  channels/        # Real-time relay for game rooms
  controllers/     # Request handlers organized by feature
  models/          # Domain models (User, Collection, MagicCard, etc.)
  views/           # ERB templates
  javascript/
    controllers/   # Stimulus controllers for interactivity
  jobs/            # Background job processors
  services/        # Business logic (deck building, search, etc.)

config/
  database.yml     # Multi-database configuration
  recurring.yml    # Scheduled jobs
  routes.rb        # Application routing

db/
  schema.rb        # Primary database schema
  queue_schema.rb  # Job queue schema
```

## Key models

- **User** - Account with collections, decks, and game records
- **Collection** - Container for cards with type variations (bulk, deck, commander)
- **MagicCard** - A single card printing and its metadata
- **CollectionMagicCard** - Card ownership with quantities and prices
- **WantListItem** - A card a user is looking for
- **Trade** - A proposal between two users, with cards on each side
- **PriceAlert** - A rule for when to notify a user about a price
- **TrackedDeck** - Commander deck with statistics
- **CommanderGame** - Game record with win conditions and ratings
- **PreconDeck** - Official preconstructed deck listings
- **Room** - An online game session for the game client
