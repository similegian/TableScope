# Test Coverage

Vitest collects coverage on every unit test run, configured under `test` in
[`angular.json`](../angular.json).

## Commands

| Command | What it does |
|---|---|
| `npm test` | Runs the tests, prints coverage and fails below the thresholds |
| `npm run test:coverage:watch` | Re-runs tests as you edit |
| `npm run coverage:open` | Opens the HTML report from the last run (macOS) |

## Thresholds

Branches, functions, lines and statements each have to reach 70%, or `npm test`, and therefore CI, fails.

## Reports

Reports are written to `coverage/tablescope/`, which is not committed:

- `index.html`: browsable report, file by file and line by line
- `lcov.info`, `coverage-final.json`: machine-readable formats

Spec files, type definitions and the bootstrap file `main.ts` are excluded.
