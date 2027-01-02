# Mock Backend

A lightweight Node.js mock server that implements the full API contract from
[`docs/api-contract.md`](../api-contract.md). Use it to develop and test the frontend without
running a real backend.

No dependencies beyond Node itself — no npm install required.

---

## Usage

```bash
node docs/mock-server/server.js
```

The server runs on `http://localhost:3001` and can be reached only from the same computer.

To try the app with a slow server, let the activity wait for some seconds. The app gives up after 10:

```bash
node docs/mock-server/server.js --delay 5
```

To try the app with a database that the server knows but cannot read, name it. Without the option it is back after a restart:

```bash
node docs/mock-server/server.js --stopped sports2020
```

Then start the Angular app in a separate terminal:

```bash
cd frontend/angular
npm start
```

Open `http://localhost:4200`, choose **Add server**, and enter `http://localhost:3001` as the
base URL. The app remembers the server for next time.

---

## Fixture Data

Two databases are configured: `sports2020` and `inventory`.

Counters increment randomly on each `/stats` request to simulate live activity,
so delta values will be non-zero after the first refresh.

Session filtering is supported — `/stats?session_id=N` returns every table, with less
activity, and none for about half of them.

`archive` in `sports2020` is a table that the database does not count.

Both databases have index activity. `customer` in `sports2020` has an index, `Comments`, that the database does not count.

---

## What It Covers

- `GET /api/health` — returns `ok` and version `1`
- `GET /api/databases` — returns two databases
- `GET /api/databases/{db_id}/stats` — returns all tables with live-incrementing counters
- `GET /api/databases/{db_id}/stats?session_id={n}` — returns the stats of one session
- `GET /api/databases/{db_id}/sessions` — returns active sessions
- `GET /api/databases/{db_id}/indexes` — returns the indexes of every table
- `GET /api/databases/{db_id}/stats?indexes=true` — adds the reads of each index to its table
- CORS headers on all responses — works with Angular dev server on a different port
- HTTP 404 for an unknown `db_id`, and for the stopped one
- HTTP 400 for an invalid `session_id`
- HTTP 405 for non-GET methods