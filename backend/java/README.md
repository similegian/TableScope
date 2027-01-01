# TableScope: Java backend

The [API](../../docs/api-contract.md) as a Java server, made for several types of database: OpenEdge and PostgreSQL. It is
not finished: see [issue 43](https://github.com/similegian/TableScope/issues/43).

| Path, in `src/main/java/tablescope` | What is there |
|---|---|
| `http/` | Addresses, errors, CORS and the files of the web app. Knows no SQL |
| `api/` | Builds the answers, with the rules that all databases share |
| `db/DatabaseType.java` | What a type of database has to provide, as in `OpenEdge.java` and `PostgreSql.java`. Add others to its list |
| `Settings.java` | Reads `tablescope.properties` |

## Build

Run `mvn package` in this folder. It needs Java 17 or later, runs the tests, and makes `target/tablescope.jar`.

## Run

Put these next to each other:

- `tablescope.jar`
- `drivers`, a folder with the JDBC driver of each type of database that you use:
  - OpenEdge: `openedge.jar`, a copy of `$DLC/java/openedge.jar` from your own OpenEdge installation. It belongs to Progress, so
    **never add it to this repository or a release.**
  - PostgreSQL: `postgresql-<version>.jar` from <https://jdbc.postgresql.org>
- `app`, optional: a copy of the folder `frontend/angular/dist/tablescope/browser`, made by `npm run build` in `frontend/angular`.
  Without it, the server has only the API
- `tablescope.properties`:

  ```properties
  # Only needed for copies of the web app at other addresses
  allowed.origins=http://localhost:4200

  # sports2020 is the db_id. Use the same one as on another TableScope server to keep pins and thresholds
  database.sports2020.label=Sports 2020
  database.sports2020.type=openedge
  database.sports2020.url=jdbc:datadirect:openedge://localhost:15000;databaseName=sports2020
  database.sports2020.user=tablescope
  # The name of an environment variable. Or use database.sports2020.password, with \\ for each backslash in it
  database.sports2020.password.env=SPORTS2020_PASSWORD

  database.shop.label=Shop
  database.shop.type=postgresql
  database.shop.url=jdbc:postgresql://localhost:5432/shop
  database.shop.user=tablescope
  database.shop.password.env=SHOP_PASSWORD
  ```

Then run `java -jar tablescope.jar` in that folder. The server listens on `localhost`, port 8080, unless `host` and `port` say
otherwise. The API has no login, so think twice before changing `host`.

Open <http://localhost:8080> for the web app, choose **Add server**, and enter the same address as the base URL. `127.0.0.1` instead
of `localhost` counts as another address.

For OpenEdge, the user needs only `SELECT` on `PUB."_File"`, `PUB."_TableStat"`, `PUB."_UserTableStat"`, `PUB."_Connect"` and `PUB."_DbStatus"`.

For PostgreSQL, it needs only a role that shows the sessions of other users. Without it, the server does not list the database:

```sql
CREATE USER tablescope PASSWORD '...';
GRANT pg_read_all_stats TO tablescope;
```

## PostgreSQL

It needs version 15 or later.

- Reads are the rows that PostgreSQL fetched, by scans of the table and by indexes.
- Activity appears after its transaction has ended, and up to 10 seconds later.
- There are no counters per session, so a selected session has no tables.
- Tables have the name of their schema in front, except those in `public`. So a new table never changes the name of another one,
  under which pins and thresholds are saved.
- Partitions are in the list, but the partitioned table is not, because PostgreSQL counts nothing for it. Temporary tables are not
  in the list either.
- The counters survive a normal restart, but not a crash. `counting_since` is the time of the last reset or crash.
- With `track_counts = off`, all tables are marked as not counted.

## Hanging reads

If a read takes longer than 5 seconds, the server gives up that connection, and the database counts as one that cannot be read now.
If three connections hang, it opens no more until one of them ends, and the log says so. If they never end, restart the server.

## Tests

`mvn package` runs the tests with a fake database. If the environment variable `DLC` has the folder of an OpenEdge installation, it
also runs `OpenEdgeDatabaseTest`, which makes a temporary database in `target/openedge`, starts it, and deletes it again. That takes
about a minute. GitHub has no OpenEdge, so run these tests yourself after a change to `OpenEdge.java`, `Sql.java` or
`Database.java`.

If `POSTGRESQL_BIN` has the folder of `initdb` and `pg_ctl`, it runs `PostgreSqlDatabaseTest` in the same way, in `target/postgresql`.
GitHub does that for every pull request, with the oldest and the newest version that is supported.

They do not cover a query that hangs in the real driver of OpenEdge. To try that, suspend the process `_sqlsrv2` of a test database.
