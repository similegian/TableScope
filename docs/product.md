# What TableScope does, and why

TableScope answers one question: **what is happening on the tables of this database right now?** It shows how many reads,
creates, updates and deletes each table gets, for all sessions or a single one.

## Goals

- Useful within a minute, with little to install.
- One app for several servers and databases, in a browser or as a Windows app.
- The app does not change when the server, its language or the database changes. The [API contract](api-contract.md) is all they
  share.
- A developer can see what only their own session does.

Not goals: keeping history, a login, browsing schemas, running queries, or writing to the database.

## Behaviour

### Servers, databases and sessions

- Users keep their own list of servers. Nothing is chosen for them the first time. After that, the app returns to the server,
  database and session used last.
- The app shows itself at once and says which server it is contacting, so a slow server never leaves a blank page.
- If something goes wrong with a request, the app says what: no connection, no answer in time, an unknown address, an error of the
  server, or an answer that it does not understand.
- If the list of databases cannot be loaded, the app keeps the selection and lets the user try again.
- If the server cannot be reached, the app says so and keeps the selection, so that connecting again returns to the same place.
- If a server uses an unknown API version, the user is warned and may go on.
- If the server says that it cannot read the last database now, the app keeps the database and session, says so, and lets the user
  try again or choose another database. It does not open another one by itself. Connecting to the same server again returns there too.
- If the server knows databases but can read none of them, the app says that, and not that none are configured.
- A single database is opened without asking, also if the server knows others that it cannot read now.
- Sessions are listed with their number, user name and, if the server knows it, the address of the client. Many applications use one
  user name for everyone, so the name alone says little.
- Choosing another server, database or session clears the data and starts new baselines.
- If the selected session ends, the app returns to all sessions. A session with the same number but another start time is a
  different one.
- If the app cannot check that the selected session is still the same one, it keeps the session and the last data, marks the data as
  stale and says why. That includes the start. It never shows all sessions instead.
- If the list of databases or sessions is missing, or an entry has no usable ID, the request has failed. It does not say that
  something is gone.

### Numbers

All figures are changes since a baseline, never raw counters.

| Window | Counts from |
|---|---|
| Since Reset | The last Reset. Before the first one, the start of the database |
| Since Last Refresh | The refresh before this one. The first data counts from the start of the database |
| Since Database Start | The start of the database, or of the selected session |

- If the database starts counting again, after a restart or a reset of its statistics, the app starts new baselines at zero and says
  so. The notice stays until the next Reset.
- A counter that goes down otherwise counts as no activity.
- Zero is shown as a dash.
- Until the first data is there, the totals show "…", and nothing can be exported. If the first load fails, only the error is shown.
- Tables that the database does not count say "not counted", and a notice says how many there are, even if they are hidden.

### Table

- Sorted by total, highest first. The first click on a number column shows the busiest tables first.
- Pinned tables stay on top and are never hidden by the search or Hide Inactive.
- Choosing Since Last Refresh turns Hide Inactive on. It can be turned off again.
- Thresholds mark a value that reaches a limit as warning or critical. Critical wins. Each mark has a text label too, so it does not
  depend on colour.
- The CSV export contains the rows as shown, on all pages. Its name says which server, database, window and session it is from, and
  whether the data was stale. Its headings are for people, as on the screen, not for programs.

### Index activity

Shows which indexes an action read. It is what the database did with an index since the baseline, not how often a query chose it:
OpenEdge does not count that. So the app never calls it "index usage".

- An **Index activity** toggle, off the first time and then remembered. It is only shown if the server supports it for the database.
- Off: no index data is requested and rows cannot be expanded, so refreshes cost no more than without it.
- On: each table row expands to its indexes: name with a mark, (p) for primary, (u) for unique or (pu) for both, with a tooltip that spells it out, Reads, then fields. Sorted by Reads, highest first.
- Session, window, Refresh, Reset and Hide Inactive apply to indexes as to tables.
- With Hide Inactive on, indexes without reads are left out. A table with none left says "No index reads".
- A table with index reads but no table activity counts as active, only while the toggle is on.
- Indexes that are not counted say "not counted". The section says how many there are, even if they are hidden.
- Several sections can be open. They stay open until another database is chosen or the app closes. There is no "expand all".
- With the toggle off, Reset still reads the indexes once, and starts tables and indexes from that same reading, so that their
  numbers fit. Until the read is done, the app says that it is resetting, so that nothing to be measured starts too early. Then it
  says that it is done, until the next refresh. If the read fails, or has no indexes, the tables start from the last data as usual,
  the indexes show "…" until the next Reset, and the app says so.
- Without earlier numbers to compare with, for example with Since Last Refresh just after switching the toggle on, it shows "…".
- The names and fields of the indexes are loaded when the toggle is switched on.
- There is no index search, and no pins, thresholds or CSV export for indexes. The CSV export does not change.

### Refreshing

- Manual, or every 3, 5, 10 or 30 seconds.
- An automatic refresh is skipped while another one is running. Otherwise a server slower than the interval would never get to
  answer.
- If only the list of sessions cannot be loaded while all sessions are shown, the old list stays without a message. The numbers are
  right, and a session is checked before its activity is shown.
- If a refresh fails, the last data stays, marked as stale. Failed requests are not repeated, because the next refresh does that.
- Screen readers announce manual refreshes, stale data and errors, but not every automatic refresh.

### Saved settings

- Everything is saved in the user's browser, or in a file of the user for the Windows app. Nothing is sent to the server.
- Pins and thresholds belong to one database on one server. They stay when the server's name or address changes.
- If they cannot be saved, changes still work and the app warns that they will be forgotten.

### The Windows app

It behaves as above, except for this:

- It can also use the databases that its own session is connected to. They are at the top of the list of servers and cannot be
  removed. If no server was used before and there is such a database, the app opens it at once.
- It never saves the user name or password of a database.
- It starts as a narrow window at the side of the screen, and remembers its size and place. When it is narrow, texts are shorter,
  numbers from 100,000 are rounded, and signs replace the text labels of the thresholds.
- It can show only the table. Stale data, errors and restarts of the database are still shown, and also whether a filter or a
  session limits what is there, including Hide Inactive. How many tables are not counted is only shown with everything else.
- The API always has to be at `/api` below the base URL of a server. The web app can use another path.
- When it is narrow, the fields of an index are a tooltip.
- The title shows how many tables have a critical value, so that the taskbar tells it when another app covers the window.
- Times are always in 24 hours.

## Decisions

**Changes instead of raw counters.** The counters only grow, from the start of the database. Without a starting point they say
nothing about now.

**The first baseline is zero.** The app then shows something useful at once, like other database monitors do.

**Old data stays when the server is gone.** An empty screen says nothing. The last numbers may help to find the problem.

**The baseline stays after an outage.** Resetting it would silently hide what happened meanwhile. The user can reset it. Only if the
database started counting again is the old baseline useless, because activity would look like none until the old numbers are passed.

**At least 3 seconds between refreshes.** Each one costs the monitored database very little, so the server has no limit of its own and
keeps no answers for others. But it costs PASOE about 0.1 seconds of processor time, so at 1 second, 20 viewers would need about 2 processors.
The numbers would also change before anyone could read them. See [the load to expect](deploy-pasoe.md#load-to-expect).

**The server sends all tables.** Even 2,000 are only about 140 KB, so the app can sort and search without asking again.

**Auto-refresh loads the sessions only while one is selected.** They change rarely. But a database can give the number of an ended
session to a new one, and the app must not show one as the other.

**The Windows app reads databases by the same rules as the server.** It uses the same classes, so the numbers are the same with
and without a server.

**The Windows app is narrow by default.** It is used next to the app that causes the activity, which needs most of the screen.

**No login.** TableScope is a diagnostic tool for developers and database administrators, for use inside an organisation's own network.
Leaving out accounts keeps it easy to set up. It only reads statistics: it never changes a database or shows what is in its tables.

**Settings in a file, not in the build.** `assets/config.json` can be changed on the server without building again.

**Addresses with `#`.** The app then works in any folder of any web server, without rules for redirecting addresses.

## Known limitations

- **No login.** Anyone who can reach the server sees table names, activity, user names, process IDs and client addresses. Restrict
  access through the network.
- **Restarted databases, on servers that do not send `counting_since`.** The app cannot tell that the counters started again at zero,
  and shows no activity until the old numbers are passed. Reset the baseline after a restart. The OpenEdge server sends it.
- **Tables that are not counted.** OpenEdge counts only a range of tables, by default the first 50. See
  [Deploying on PASOE](deploy-pasoe.md#1-count-every-table-and-index).
- **Settings do not move** between browsers, computers, or the web app and the Windows app.
- **PostgreSQL offers only all sessions,** because it has no counters per session. It also shows activity only after the transaction
  has ended, and up to 10 seconds later. It keeps its counters over a normal restart, so "Since Database Start" can
  reach further back.
- **PostgreSQL does not count every read.** Rows taken from an index alone are missing, so a table can look less active than it is.
- **Resetting one table in PostgreSQL** looks like a reset of all. The app then shows the older activity of the other tables again.
  Reset the baseline afterwards.
- **Only OpenEdge and PostgreSQL so far,** and PostgreSQL only with the Java server.
