# Kaluxtenix

A workout tracker for weights and calisthenics, with daily body weight in the same place.
One Rails app serves the web UI and a JSON API (`/api/v1`) for other clients.

## Setup

Needs the Ruby in `.ruby-version` and a local Postgres server.

    bin/setup

This creates the databases and seeds a development login: `dev@example.com` / `password`.

There is no public sign-up. Create an account from the command line; it asks for the password:

    bin/rails 'users:create[you@example.com]'

## Tests

    bin/rails test   # tests only
    bin/ci           # everything: style, security checks, tests and seeds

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
