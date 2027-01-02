# TableScope: OpenEdge backend

The [API](../../docs/api-contract.md) for OpenEdge databases, as a PASOE web handler. To install it, see
[Deploying on PASOE](../../docs/deploy-pasoe.md).

| Path | What is there |
|---|---|
| `src/AppServer/TableScopeHandler.cls` | Addresses, errors and sending the response |
| `src/api/ResponseBuilder.cls` | Builds the answers. The [Windows app](../../frontend/oenetgui) uses it without PASOE |
| `src/data/TableStats.cls` | Reads the statistics from the database's virtual system tables |
| `deploy/` | PASOE settings, and the redirect from the short address to the app |
| `test/` | The tests, and the schema of their database |
| `build.xml` | Builds `build/TableScope.war`, and runs the tests |

## Build

Run `$DLC/bin/proant` in this folder. It needs only OpenEdge, which includes Ant and the compiler tasks. No database is needed,
because the source uses only dynamic queries.

The WAR starts as a copy of `$DLC/servers/pasoe/extras/oeabl.war`, the empty web application of your own OpenEdge installation.
It belongs to Progress, so **neither it nor a WAR made from it may be added to this repository.** The same goes for files that
Developer Studio copies from it, such as `PASOEContent/`.

The build stops if a security setting could not be changed, for example because another OpenEdge version names it differently.

## Good to know

- **Security settings:** the login model is `anonymous`. PASOE then uses fixed rules and ignores `oeablSecurity.csv`.
- **Session numbers:** the API uses `_Connect-Id`, but `_UserTableStat` uses `_Connect-Usr`. `ResponseBuilder.cls` translates them.
- **Speed:** `_UserTableStat` has an index only on its record number. Searching it by session or table reads the records of all
  sessions before that one, for every table: 28 seconds with 800 tables and user number 50. `TableStats.cls` calculates the record numbers instead.
- **Tables that are not counted:** tables outside `-tablerangesize` have no statistics record. Idle ones inside it do. The
  same goes for indexes and `-indexrangesize`.
- **Index activity:** `_IndexStat-id` and `_UserIndexStat-Num` are the index number, `_Idx-num`. `_UserIndexStat` has blocks
  of records per session like `_UserTableStat`. The time goes into handling thousands of indexes in ABL more than into
  reading them, so look there to make it faster.
- **Tables with the same name:** SQL can make them if their owners differ. Only then, all but the one of `PUB` get the owner in front. So
  a new table can change the name of an older one, and take over the pins and thresholds that are saved under it. SQL also allows
  dots in names. Such names are in quotes, as in `"SALES.CUSTOMER"`.
- **Errors:** details go to the agent log and never to the client. PASOE itself refuses `TRACE` and non-standard methods, with an
  HTML page, before they reach the handler.

## Tests

Run `$DLC/bin/proant test` in this folder. It creates a small database in `build/`, starts it, runs the ABLUnit tests in `test/`,
and stops it again. It needs only OpenEdge, but no PASOE instance. For a moment the database also uses port 23853. If that is not
free, choose another one with `-Dtest.db.port=`.

GitHub does not run these tests, because its machines have no OpenEdge. Run them before opening a pull request.

The tests call the handler directly, with a fake request. They do not cover:

- What PASOE does: the addresses in `deploy/Merge.properties`, the security settings, and sending the response
- Naming a database that has stopped as unavailable, because stopping it also ends the session that runs the tests

So try changes on a PASOE instance too. Use a new one, not one that others need.
