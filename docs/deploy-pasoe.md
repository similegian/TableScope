# Deploying TableScope on PASOE

This puts the API and the Angular app in one PASOE web application, so both have the same address:

| Part | Address |
|---|---|
| App | `http://<host>:<port>/tablescope/static/app/` |
| API | `http://<host>:<port>/tablescope/web/api/` |
| Base URL to enter in the app | `http://<host>:<port>/tablescope/web` |

`tablescope` is the name given to the web application in step 4. Another name works too, but upper and lower case matter in
the address.

> Tried on 2026-12-30 with a new PASOE instance (OpenEdge 12.8 on Windows, production security model) and a `sports2020`
> database. The Unix commands have not been tried.

## Before you start

- **OpenEdge 12.8 with PASOE**, on the machine where you build the WAR too. Other versions have not been tried. `$DLC` below is
  its installation folder.
- **A PASOE instance,** new or existing. `$CATALINA_BASE` below is its folder. For one that already runs other
  applications, read [Using an existing instance](#using-an-existing-instance) first.
- **Restricted network access.** TableScope has no login. Anyone who can reach the port can see table names, activity,
  user names, process IDs and client addresses. Allow only trusted machines, and do not make it reachable from the internet.

The commands are for Unix. On Windows, use `tcman.bat`, `%CATALINA_BASE%` and `%DLC%`.

## 1. Count every table and index

OpenEdge collects statistics only for a range of table numbers, by default the first 50. **TableScope shows tables outside
that range as "not counted".**

Find the highest table number, connected to the database:

```abl
FOR EACH _File NO-LOCK WHERE _File._File-Number > 0 AND _File._Tbl-Type = "T"
    BY _File._File-Number DESCENDING:
    DISPLAY _File._File-Number _File._File-Name.
    LEAVE.
END.
```

Start the database with a range that covers it, with room for new tables. For a highest number of 180:

```
-basetable 1 -tablerangesize 250
```

The statistics per session use the same range, unless `-usertablerangesize` is set. A larger range uses more shared memory
for every user.

Indexes have a range of their own, also 50 by default. It only matters for **Index activity**, which shows indexes outside
it as "not counted". Even `sports2020` has more indexes than that. Find the highest index number:

```abl
FOR EACH _File NO-LOCK WHERE _File._File-Number > 0 AND _File._Tbl-Type = "T",
    EACH _Index OF _File NO-LOCK BY _Index._Idx-num DESCENDING:
    DISPLAY _Index._Idx-num _File._File-Name _Index._Index-Name.
    LEAVE.
END.
```

Set its range the same way. For a highest number of 400:

```
-baseindex 1 -indexrangesize 500
```

The statistics per session use this range too, unless `-userindexrangesize` is set.

## 2. Connect PASOE to the database

TableScope lists the databases that the PASOE agent is connected to. There is no list of its own to maintain.

Stop the instance:

```bash
$CATALINA_BASE/bin/tcman.sh stop
```

In `$CATALINA_BASE/conf/openedge.properties`, go to the section `[AppServer.SessMgr.<instance>]`. If it has an
`agentStartupParam`, add the connection to the end of that line. A new instance does not have one there, so add the line,
including the `-T` part, which it replaces from the general `[AppServer.SessMgr]` section:

```properties
[AppServer.SessMgr.<instance>]
    agentStartupParam=-T "${catalina.base}/temp" -db sports2020 -ld sports2020 -H dbhost -S 20000
```

- Repeat `-db … -ld … -H … -S …` for each database.
- The logical name (`-ld`) becomes the `db_id` in the API, so use only lowercase letters, digits, `-` and `_`. The app saves
  pins and thresholds under it, so do not change it later.

## 3. Build the WAR

Download `tablescope-pasoe-<version>.zip` from the [releases](https://github.com/similegian/TableScope/releases) and unzip it on a
machine with OpenEdge. It contains the built app and the source of the API. In its folder:

```bash
cd backend/oeabl
$DLC/bin/proant
```

`proant` is the Ant that comes with OpenEdge. The result is `build/TableScope.war`, with the API and the app. It is based on
the empty web application in your OpenEdge installation, which belongs to Progress. That is why this project has no WAR to
download, and why yours is only for your own use.

Leave the app's `assets/config.json` as it is. Its `apiBase` applies to every server in the app, so with the default `/api`
one app can use PASOE and other servers side by side, and the same base URL works in every copy of the app. A server has to
[allow the copies at other addresses](#optional-use-the-app-from-another-address).

### Optional: build the app yourself

Without the zip, for example to try a change, build the app before the WAR. This needs Node.js, in the version in
[`.node-version`](https://github.com/similegian/TableScope/blob/main/frontend/angular/.node-version):

```bash
cd frontend/angular
npm ci
npm run build -- --base-href ./
```

`--base-href ./` lets the app run from any folder. **Without it, the page would stay blank.** If OpenEdge is on another machine,
copy the project there, including `frontend/angular/dist`.

### Optional: use the app from another address

A browser lets the app use this API only if both have the same address, meaning the same protocol, host and port. This stops
other websites from reading the data through the browser of someone who can reach the server.

To use a copy of the app from another address, such as another PASOE server or `npm start` during development, list that
address when you build the WAR:

```bash
$DLC/bin/proant "-Dallowed.origins=http://localhost:4200,https://other-server.example.com"
```

To change it later without building, edit `OECORSFilter.allowDomains` in
`$CATALINA_BASE/webapps/tablescope/WEB-INF/oeablSecurity.properties` and restart the instance. **Do not leave the value blank,
and keep `OECORSFilter.allowAll=false`. Otherwise every website is allowed.**

## 4. Deploy it

With the instance still stopped:

```bash
$CATALINA_BASE/bin/tcman.sh deploy -a tablescope build/TableScope.war
$CATALINA_BASE/bin/tcman.sh start
```

The start can take half a minute. Deploying also adds TableScope to `openedge.properties` and maps the API addresses to the
handler, so there is nothing to add by hand.

Check it before going on:

```bash
curl http://<host>:<port>/tablescope/web/api/health
curl http://<host>:<port>/tablescope/web/api/databases
```

The first returns `"status":"ok"`. The second lists each database from step 2.

## 5. Try it

1. Open `http://<host>:<port>/tablescope`, which leads to the app.
2. Check that the header shows the version you installed.
3. Choose **Add server** and enter `http://<host>:<port>/tablescope/web` as the base URL.
4. Choose **Connect**, and a database if there are several.
5. Read some records from a table in another session, and choose **Refresh**. The reads of that table go up.
6. Select that session, and check that its reads are shown.

Servers are saved in each user's browser, so every user adds them once.

## Updating

Build the new WAR as in step 3, with the same `allowed.origins` if you set any. Then replace the old version:

```bash
$CATALINA_BASE/bin/tcman.sh stop
$CATALINA_BASE/bin/tcman.sh undeploy tablescope
$CATALINA_BASE/bin/tcman.sh deploy -a tablescope build/TableScope.war
$CATALINA_BASE/bin/tcman.sh start
```

If only the app has changed, you can avoid the restart: replace the contents of
`$CATALINA_BASE/webapps/tablescope/static/app` with those of `frontend/angular/dist/tablescope/browser`.

Users get the new version when they reload the page.

## Using an existing instance

- **Restart:** the instance has to stop for steps 2 to 4, so its other applications are down for a moment.
- **Databases:** the web applications of one ABL application share its database connections. TableScope shows every database
  that this ABL application is connected to, to anyone who can open it.
- **Keeping it apart:** to give TableScope its own agents and connections, deploy it under an ABL application of its own, by
  adding a name at the end of the deploy command in step 4. The database connection then goes into the section
  `[AppServer.SessMgr.<that name>]`, after deploying.
- **Folder names:** Windows ignores upper and lower case in them, so `tablescope` cannot be deployed next to an older
  `TableScope`. Undeploy that first.

## Load to expect

Measured on 2026-12-31 in a virtual machine with 2 processors that ran PASOE and the databases (OpenEdge 12.8 on Windows, connected
over TCP). Up to 20 viewers refreshed every 5 seconds, spread evenly, for all sessions or for a single one:

| Tables | Response time, median | Processor time per refresh: PASOE | Database |
|---|---|---|---|
| 800 | About 0.1 seconds | About 0.15 seconds | A few milliseconds or less |
| 2,000 | About 0.1 seconds | About 0.15 seconds | About 1 millisecond or less |

When 20 viewers refreshed at the same moment, the slowest answer took 0.9 seconds with 800 tables, and 2.2 with 2,000.

With 20 viewers refreshing every 3 seconds, the shortest interval in the app, PASOE used 0.5 to 0.6 processors with 800 tables, and
0.7 to 0.9 with 2,000. The response times stayed the same.

Nearly all the work is done by PASOE, so to keep it away from a busy database, run PASOE on another machine.

**Index activity** costs more while it is switched on. Without PASOE, in the same virtual machine and with 4 indexes per
table, building a refresh took about 0.4 seconds with 800 tables instead of 0.1, and 0.8 instead of 0.2 with 2,000. Loading
the names and fields, once, took 0.6 and 1.2 seconds.

## If something is wrong

| What you see | Likely cause |
|---|---|
| 403 or 404 for every API address | `openedge.properties` has no `[<instance>.tablescope.WEB]` section. Undeploy, and deploy the WAR from step 3 again |
| 404 for `/tablescope/static/app/`, or PASOE's home page instead of the app | The WAR was built without the app. The end of the `proant` output says so. Use the zip, or build the app first |
| "Could not connect" when adding the server | The base URL does not end in `/tablescope/web`, or `apiBase` in `config.json` is not `/api`. Try the `curl` commands from step 4 |
| "Could not connect", but the `curl` commands work, and the app is at another address than the API | The server does not allow that address. See [Use the app from another address](#optional-use-the-app-from-another-address) |
| "Could not connect" on a server that worked before, and the `curl` commands get no answer either | A database that the agent connects to may have stopped. PASOE then cannot start new sessions, and requests wait without an answer. Start the database again. PASOE reconnects by itself within seconds, without a restart |
| "Could not connect" only when the app is opened over HTTPS | The server's base URL starts with `http://`, which browsers block. Use `https://` |
| "No databases are configured" | The agent is not connected to a database. Check step 2 and the agent log in `$CATALINA_BASE/logs` |
| A database "cannot be read now" | It has stopped. PASOE says so only for the first seconds, and then gives no answer at all, as above. Start the database again, then choose **Try again** |
| "Could not connect", or stale data, on the first try after a pause, then fast. Requests on the server itself are always fast | PASOE looks up the name of the server's own address, and no DNS server answers. This took 12 seconds in our test, and the app gives up after 10. Give the address a name in DNS, or in the server's `hosts` file, for example `192.168.1.20 tablescope-server` |
| Tables or indexes are "not counted" | They are outside the ranges from step 1 |

## Progress documentation

- [Deploy a web application](https://docs.progress.com/bundle/pas-for-openedge-reference/page/Deploy-a-web-application-deploy.html)
  and [undeploy](https://docs.progress.com/bundle/pas-for-openedge-reference/page/Undeploy-a-web-application-undeploy.html)
- [Connect PASOE to a database](https://community.progress.com/articles/Knowledge/How-to-make-a-database-connection-with-the-Progress-Application-Server-PASOE)
- [Table range size](https://docs.progress.com/bundle/openedge-database-management/page/Table-Range-Size-tablerangesize.html)
  and [how to calculate it](https://community.progress.com/articles/Knowledge/000048306)
