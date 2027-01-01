# TableScope: Java backend

The [API](../../docs/api-contract.md) as a Java server, made for several types of database. So far there is only OpenEdge, which it
reads with SQL. It is not finished: see [issue 43](https://github.com/similegian/TableScope/issues/43).

| Path, in `src/main/java/tablescope` | What is there |
|---|---|
| `http/` | Addresses, errors, CORS and the files of the web app. Knows no SQL |
| `api/` | Builds the answers, with the rules that all databases share |
| `db/DatabaseType.java` | What a type of database has to provide. `OpenEdge.java` is the first. Add others to its list |
| `Settings.java` | Reads `tablescope.properties` |

## Build

Run `mvn package` in this folder. It needs Java 17 or later, runs the tests, and makes `target/tablescope.jar`.

## Run

Put these next to each other:

- `tablescope.jar`
- `drivers/openedge.jar`, a copy of `$DLC/java/openedge.jar` from your own OpenEdge installation. It belongs to Progress, so
  **never add it to this repository or a release.**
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
  ```

Then run `java -jar tablescope.jar` in that folder. The server listens on `localhost`, port 8080, unless `host` and `port` say
otherwise. The API has no login, so think twice before changing `host`.

Open <http://localhost:8080> for the web app, choose **Add server**, and enter the same address as the base URL. `127.0.0.1` instead
of `localhost` counts as another address.

The user needs only `SELECT` on `PUB."_File"`, `PUB."_TableStat"`, `PUB."_UserTableStat"`, `PUB."_Connect"` and `PUB."_DbStatus"`.

If a read takes longer than 5 seconds, the server gives up that connection, and the database counts as one that cannot be read now.
If three connections hang, it opens no more until one of them ends, and the log says so. If they never end, restart the server.

## Tests

`mvn package` runs the tests with a fake database. If the environment variable `DLC` has the folder of an OpenEdge installation, it
also runs `OpenEdgeDatabaseTest`, which makes a temporary database in `target/openedge`, starts it, and deletes it again. That takes
about a minute. GitHub has no OpenEdge, so run these tests yourself after a change to `OpenEdge.java` or `Database.java`.

They do not cover a query that hangs in the real driver. To try that, suspend the process `_sqlsrv2` of a test database.
