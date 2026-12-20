# Contributing

This is a wound-down product published so the code can be useful. No support is
offered and there is no roadmap; issues and pull requests may go unanswered.
That said, a clear report or a small, tested patch is welcome.

## Before you open a pull request

- **Run the tests you touch.** `pytest` from the repo root runs the whole suite;
  modules that need a live Postgres or a seeded dataset skip themselves with the
  reason attached (see `tests/conftest.py`). A change that turns a skip into a
  failure is a change that is not ready.
- **Say which side is wrong.** When a test and the code disagree, decide which
  one is right and say so in the commit message. Do not delete a test, skip it,
  or loosen an assertion to make a suite green: if the assertion is wrong, say
  why, in the open.
- **One idea per commit.** A commit that changes behaviour and reformats a file
  cannot be reviewed, and this repository's history is meant to be readable.
- **No data.** No real chat exports, no phone numbers, no broker names, no
  building posts. Fixtures use synthetic values in the `9000000xxx` range.
- **No new services.** The self-host profile is deliberately plain Postgres, a
  PostgREST container, the API and the MCP server. A change that needs a paid
  service or new infrastructure is a different project.

## Two paths git will not add for you

`.gitignore` excludes `.github/` and `scripts/`, so `git add -A` silently drops
a workflow change and CI then runs the old one. Anything under `.github/` needs
`git add -f .github/...` in the same commit. `scripts/` is operator tooling and
is not part of this repository at all.

`.dockerignore` excludes `tests/`, because an image is built from the build
context and ships whatever is in it. Keep it that way: a fixture with a real
phone number in it would end up in a published layer.

## The self-host stack

`docker compose up -d --build` starts it. `selfhost/ci/ingest_then_search.py`
and `apps/mcp/scripts/selfhost-smoke.mjs` are what CI runs against it, so run
them locally if you change the ingest route, the extraction path, the typed
views or the MCP tools.

## Reporting something

Open an issue with the template. What helps most: the command you ran, what you
expected, what happened, and whether the database was empty or already had data.
