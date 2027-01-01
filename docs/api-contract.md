# API contract

What a TableScope server has to provide, whatever its language or database. This is the only thing the app and a server need to
agree on.

Paths are shown with the default prefix `/api`. A server may use another one, such as `/tablescope/web/api` on PASOE.

## `GET /api/health`

Tells whether the server is running, and which version of this contract it follows. It should not need a database.

```json
{ "status": "ok", "version": "1", "timestamp": "2024-03-01T14:22:00Z" }
```

| Field | Required | Meaning |
|---|---|---|
| `status` | Yes | Always `"ok"` |
| `version` | Yes | `"1"`. Goes up with every breaking change |
| `timestamp` | Yes | Current time of the server |

## `GET /api/databases`

The databases that the server can read now. The list may be empty.

```json
{
  "databases": [
    { "db_id": "sports2020", "label": "Sports 2020", "host": "192.168.1.10", "platform": "OpenEdge", "type": "PROGRESS" }
  ],
  "unavailable_db_ids": ["inventory"]
}
```

| Field | Required | Meaning |
|---|---|---|
| `db_id` | Yes | Identifies the database in all other requests. Only `a-z`, `0-9`, `-` and `_`, and unique on the server. Users' pins and thresholds are saved under it, so it should never change |
| `label` | Yes | Name to show |
| `host`, `platform` | No | Shown to the user |
| `type` | No | Kind of database, in the words of the platform. OpenEdge gives its `DBTYPE`, which is `"PROGRESS"` for its own databases |
| `index_activity` | No | `true` if the server can tell the reads of this database's indexes, see [index activity](#index-activity). Left out otherwise |
| `unavailable_db_ids` | No | Beside `databases`: the IDs of the databases that the server knows but cannot read now, for example because they have stopped. Left out if there are none. None of them is in `databases`. Without it, clients take a database that is not in the list for one that was removed |

## `GET /api/databases/{db_id}/stats`

The counters of every table, for all sessions together. The server neither sorts nor splits the list.

```json
{
  "timestamp": "2024-03-01T14:22:00Z",
  "counting_since": "2024-03-01T06:00:00.250Z",
  "tables": [
    { "table_name": "customer", "reads": 12450, "creates": 320, "updates": 89, "deletes": 12 }
  ]
}
```

| Field | Required | Meaning |
|---|---|---|
| `timestamp` | Yes | When the counters were read |
| `counting_since` | No | When the counters last started at zero: the start of the database, or a later reset of its statistics. If the database keeps its counters over a restart, the restart does not change it. If it changes, clients must not compare with older counters, so the same time always has to be written in exactly the same form. Without it, clients cannot notice a restart, so send it if possible, with milliseconds if the database knows them. It has to belong to the counters in the same response, even if they are reset while the server reads them. If the server cannot make sure of that, it answers with an error |
| `tables` | Yes | May be empty |
| `table_name` | Yes | Name of the table, unique in the list |
| `reads`, `creates`, `updates`, `deletes` | Yes | Totals since `counting_since`. Integers of 0 or more |
| `counted` | No | `false` if the database does not count this table's activity. Its counters are 0 then, and clients must not show it as a table without activity |

## `GET /api/databases/{db_id}/stats?session_id={N}`

The same, for one session since it connected. `N` is a `session_id` from the list of sessions. If the database numbers sessions
differently inside, the server translates.

The response also has `session_started_at`, if the server knows it: the `started_at` of the session that the counters belong to, in
exactly the same form as in the list of sessions. If it is not the one that the client asked for, that session has ended and the
number belongs to another one. Clients must not show the counters then. If the session ends while the server reads the counters,
`tables` is empty.

If there is no such session, or the database has no counters per session, `tables` is empty. That is not an error.

## `GET /api/databases/{db_id}/sessions`

The active sessions of the database, from which the user can choose one to look at. The list is empty if the database has no counters
per session.

```json
{
  "sessions": [
    { "session_id": 8, "username": "appuser", "pid": 12301, "client_type": "REMOTE", "client_address": "192.168.1.20", "started_at": "2024-03-01T14:22:00.417Z" }
  ]
}
```

| Field | Required | Meaning |
|---|---|---|
| `session_id` | Yes | Positive integer, unique among the active sessions. It may be used again after the session has ended |
| `username` | Yes | Blank or null if the database does not know it |
| `pid` | No | Process ID |
| `client_type` | No | For example `"REMOTE"` |
| `client_address` | No | Network address that the client connected from. Tells apart sessions that share a user name |
| `started_at` | No | When it connected. Clients use it to tell apart sessions that had the same number, so send it if possible, with milliseconds if the database knows them |

## Index activity

The reads from each index, for databases with `index_activity`. The names are a request of their own, because they hardly ever
change and are large.

### `GET /api/databases/{db_id}/indexes`

The indexes of every table. The server does not sort them.

```json
{
  "tables": [
    { "table_name": "customer", "indexes": [
      { "index_name": "CustNum", "primary": true, "unique": true, "fields": ["CustNum"] },
      { "index_name": "Name", "fields": ["Name"] }
    ] }
  ]
}
```

| Field | Required | Meaning |
|---|---|---|
| `tables` | Yes | May be empty. It is empty for a database without `index_activity` |
| `table_name` | Yes | The same name as in the stats |
| `indexes` | Yes | May be empty |
| `index_name` | Yes | Unique within its table |
| `primary`, `unique` | No | `true` if it is the primary index, or a unique one. Left out otherwise |
| `fields` | No | Names of the indexed fields, in the order of the index |

### `GET /api/databases/{db_id}/stats?indexes=true`

The stats, with the reads of each index in its table. It combines with `session_id`. Without `indexes=true`, or for a database
without `index_activity`, no table has `indexes`.

```json
{ "table_name": "customer", "reads": 12450, "creates": 320, "updates": 89, "deletes": 12,
  "indexes": [ { "index_name": "CustNum", "reads": 12000 }, { "index_name": "Name", "reads": 0, "counted": false } ] }
```

| Field | Required | Meaning |
|---|---|---|
| `indexes` | No | Every index of the table |
| `index_name` | Yes | As in the list of indexes |
| `reads` | Yes | Total since `counting_since`, for the session if there is a `session_id`. An integer of 0 or more |
| `counted` | No | `false` if the database does not count this index. `reads` is 0 then |

An index can be created or removed after the client has loaded the list. Clients show the indexes of that list, and one without
reads in the stats as unknown, not as unused.

## Errors

Every error has a matching HTTP status and this body. The text must not reveal internal details.

```json
{ "error": "Database not found" }
```

| Situation | Status |
|---|---|
| `session_id` is there, but is not a positive integer. That includes an empty one | 400 |
| The server does not accept the host name in the address. A server may check that, so that no website can use its own name for it | 403 |
| Unknown address, or a `db_id` that is not in the list of databases | 404 |
| Method other than GET | 405 |
| Anything unexpected | 500 |

## Rules for both sides

- **Times** are ISO 8601 in UTC, such as `2024-03-01T14:22:00Z` or `2024-03-01T14:22:00.417Z`.
- **Unknown fields** are ignored, so new ones can be added without a new version.
- **Other addresses:** if the app is served from another address than the API, the server has to allow that address with CORS
  headers, for GET.
- **No login:** neither side may expect one. Access is restricted by the network.
