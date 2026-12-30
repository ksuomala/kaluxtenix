# Kaluxtenix

A workout tracker for weights and calisthenics, with daily body weight in the same place.
One Rails app serves the web UI and a JSON API (`/api/v1`) for other clients.

## Setup

Needs the Ruby in `.ruby-version` and a local Postgres server.

    bin/setup

This creates the databases and seeds a development login: `dev@example.com` / `password`, with a sample program and past workouts.

There is no public sign-up. Create an account from the command line; it asks for the password:

    bin/rails 'users:create[you@example.com]'

## Web UI

- **Log** (`/`) starts the next workout of the active program, or an empty one, and is where sets are logged.
- **Program** (`/programs`) is for creating programs: a calendar of weeks and days, and an editor for each workout.
- **Weight** (`/weight`) takes one body weight a day and shows the 7-day average.

Hotwire with plain CSS, no Node build. While logging, every change is first kept in the browser (`app/javascript/lib/outbox.js`)
and sent until the server confirms it, so a lost connection does not lose sets. Loading a page does need a connection.
Sets are grouped, numbered and formatted both in Ruby and in JavaScript (`workout_state.js`, `format.js`); a system test compares the two.

## Tests

    bin/rails test          # tests only
    bin/rails test:system   # main flows in headless Chrome
    bin/ci                  # everything else: style, security checks, tests and seeds

## API tokens

    bin/rails 'api_tokens:create[dev@example.com,Claude,agent]'
    curl -H "Authorization: Bearer <token>" localhost:3000/api/v1/me

`full` grants every scope. `agent` can read everything but only write programs and body weight.

## API

The contract is `openapi/v1.yaml`. The tests check every request and response against it, so change both together.
`GET /api/v1/changes` returns everything changed since a cursor, for clients that work offline.

## Conventions

- All loads are in kg. For bodyweight and hold exercises, load is the added weight; negative means assistance.
- Records are soft-deleted through `deleted_at`, so clients can sync deletions.
- Clients create records with their own UUIDs through `PUT`, so retries never create duplicates.
- Every write to a user's data goes through `User#with_lock` (see `Api::V1::BaseController#write`); sync depends on it.
