# Installing the Java server

One server for the API and the web app, for OpenEdge and PostgreSQL databases.

**TableScope has no login.** Anyone who can reach the server can see table names, activity, user names, process IDs and client
addresses, and for OpenEdge the names of indexes and their fields. By default only the computer that it runs on can.

## Before you start

- Java 17 or later, on the computer that has the database.
- **OpenEdge:** tried with 12.8. The database has to listen on TCP/IP and accept SQL clients. Tables outside `-basetable` and
  `-tablerangesize` are shown as "not counted", and indexes outside `-baseindex` and `-indexrangesize`. For the numbers of one
  session, the sizes are `-usertablerangesize` and `-userindexrangesize`. By default only 50 indexes are counted, fewer than
  `sports2020` has. So for index activity, start the database with larger values of both `-indexrangesize` and
  `-userindexrangesize`.
- **PostgreSQL:** version 15 or later.

## 1. Create the database user

The server only reads statistics, so give it a user of its own, with few rights. Choose your own password.

### OpenEdge

Run this as a database administrator, in a SQL client such as `sqlexp`.

**If the database has no users yet, first create an administrator.** As soon as there is one user, every SQL client has to log in,
and without an administrator nobody could add more users:

```sql
CREATE USER 'admin', 'another-password';
GRANT DBA TO 'admin';
COMMIT;
```

**If it has users, but no SQL administrator,** the statements below fail with "No DBA access rights (7572)". Then create a user
`sysprogress` with a password in Data Administration, and run them as that user. Delete it afterwards, because it has all rights.

Then, for every database:

```sql
GRANT SELECT ON PUB."_File" TO tablescope;
GRANT SELECT ON PUB."_TableStat" TO tablescope;
GRANT SELECT ON PUB."_UserTableStat" TO tablescope;
GRANT SELECT ON PUB."_Connect" TO tablescope;
GRANT SELECT ON PUB."_DbStatus" TO tablescope;
GRANT SELECT ON PUB."_Index" TO tablescope;
GRANT SELECT ON PUB."_Index-Field" TO tablescope;
GRANT SELECT ON PUB."_Field" TO tablescope;
GRANT SELECT ON PUB."_IndexStat" TO tablescope;
GRANT SELECT ON PUB."_UserIndexStat" TO tablescope;
CREATE USER 'tablescope', 'your-password';
COMMIT;
```

The last five `GRANT` statements are only for index activity. Without one of them, the app does not offer it, and the server says
why in its window.

### PostgreSQL

Run this as an administrator, for example in `psql`. The user needs no rights on your tables:

```sql
CREATE USER tablescope PASSWORD 'your-password';
```

## 2. Unzip it and add the driver

Download `tablescope-java-<version>.zip` from the [releases](https://github.com/similegian/TableScope/releases) and unzip it. Then copy
the JDBC driver of your database to the folder `drivers`. The zip has none, because they belong to others:

- **OpenEdge:** `openedge.jar`, from the folder `java` of your OpenEdge installation
- **PostgreSQL:** `postgresql-<version>.jar`, from <https://jdbc.postgresql.org/download/>

## 3. Enter your databases

Copy `tablescope.example.properties` to `tablescope.properties`. Change the address, name and user of your database in it, and remove
the other example.

## 4. Start it

Set the environment variable that `password.env` names, and start the server in its folder. On Linux and macOS:

```bash
export SPORTS2020_PASSWORD='your-password'
java -jar tablescope.jar
```

In the Windows command prompt:

```bat
set "SPORTS2020_PASSWORD=your-password"
java -jar tablescope.jar
```

It prints `TableScope is running at http://localhost:8080`, and runs until you press Ctrl+C. If it cannot start, it says why.

## 5. Try it

1. Open <http://localhost:8080>.
2. Choose **Add server**, and enter `http://localhost:8080` as the base URL. `127.0.0.1` would count as another address.
3. Choose **Connect**, and a database if there are several.

If a database is missing, the server cannot read it. The reason is in the window where the server runs.

## Opening it from other computers

Set `host` in `tablescope.properties` to the name or address of this computer in your network, and use that in the browser and as the
base URL. If you open it by other names too, or set `host` to `0.0.0.0`, list the names in `allowed.hosts`. The server answers other
names with an error, so that no website can read it through your browser.

Allow only computers that you trust, for example with a firewall, and do not make the server reachable from the internet.

## Updating

Stop the server, replace `tablescope.jar` and the folder `app` with those of the new zip, and start it again. Keep
`tablescope.properties` and `drivers`.

An OpenEdge user that was made for version 0.7.0 cannot read what index activity needs. To offer it, run the five `GRANT`
statements for it from [step 1](#openedge), and `COMMIT`.
