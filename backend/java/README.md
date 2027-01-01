# TableScope: Java backend

The [API](../../docs/api-contract.md) as a Java server, made for several types of database: OpenEdge and PostgreSQL.

| Path, in `src/main/java/tablescope` | What is there |
|---|---|
| `http/` | Addresses, errors, CORS and the files of the web app. Knows no SQL |
| `api/` | Builds the answers, with the rules that all databases share |
| `db/DatabaseType.java` | What a type of database has to provide, as in `OpenEdge.java` and `PostgreSql.java`. Add others to its list |
| `Settings.java` | Reads `tablescope.properties` |

## Build

Run `mvn package` in this folder. It needs Java 17 or later, runs the tests, and makes `target/tablescope.jar`.

## Run

To install a release, and for the database users, see [Installing the Java server](../../docs/install-java.md). To run your own build,
put these next to each other, and run `java -jar tablescope.jar` there:

- `target/tablescope.jar`
- `drivers`, a folder with the JDBC drivers. They belong to others, so **never add one to this repository or a release.**
- `tablescope.properties`, made from [`tablescope.example.properties`](tablescope.example.properties)
- `app`, optional: a copy of the folder `frontend/angular/dist/tablescope/browser`, made by `npm run build` in `frontend/angular`.
  Without it, the server has only the API

## OpenEdge

Tables made with SQL can have the same name if their owners differ. Only then, all but the one of `PUB` get the owner in front. So a
new table can change the name of an older one, and take over the pins and thresholds that are saved under it. Names with a dot are in quotes, as in `"SALES.CUSTOMER"`.

## PostgreSQL

It needs version 15 or later.

- Reads are the rows that PostgreSQL fetched, by scans of the table and by indexes. It does not count rows that it took from an index
  alone (index-only scans), so a table that is only read that way shows no reads.
- Activity appears after its transaction has ended, and up to 10 seconds later.
- There are no counters per session, so the apps offer only all sessions.
- Tables have the name of their schema in front, except those in `public`. So a new table never changes the name of another one,
  under which pins and thresholds are saved.
- Partitions are in the list, but the partitioned table is not, because PostgreSQL counts nothing for it. Temporary tables are not
  in the list either.
- The counters survive a normal restart, but not a crash. `counting_since` is the time of the last reset or crash.
  If the database has no reset time of its own, as after a crash, it is the older one of the background writer and the archiver. So
  resetting both of those changes it too, although the tables keep their counters.
- Resetting the statistics of a single table or index changes `counting_since` too, although the other tables keep their counters.
  PostgreSQL gives the same time for both kinds of reset.
- With `track_counts = off`, all tables are marked as not counted. The server sees only the setting of its own sessions. If an
  administrator sets it for some users only, that can be wrong.

## Hanging reads

If a read takes longer than 5 seconds, the server gives up that connection, and the database counts as one that cannot be read now.
If three connections hang, it opens no more until one of them ends, and the log says so. If they never end, restart the server.

The list of databases takes at most about 6 seconds, and names those that have not answered by then only as unavailable.

## Tests

`mvn package` runs the tests with a fake database. If the environment variable `DLC` has the folder of an OpenEdge installation, it
also runs `OpenEdgeDatabaseTest`, which makes a temporary database in `target/openedge`, starts it, and deletes it again. That takes
about a minute. GitHub has no OpenEdge, so run these tests yourself after a change to `OpenEdge.java`, `Sql.java` or
`Database.java`.

If `POSTGRESQL_BIN` has the folder of `initdb` and `pg_ctl`, it runs `PostgreSqlDatabaseTest` in the same way, in `target/postgresql`.
GitHub does that for every pull request, with the oldest and the newest version that is supported.

They do not cover a query that hangs in the real driver of OpenEdge. To try that, suspend the process `_sqlsrv2` of a test database.
