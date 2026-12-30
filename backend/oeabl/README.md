# TableScope: OpenEdge backend

The [API](../../docs/api-contract.md) for OpenEdge databases, as a PASOE web handler. To install it, see
[Deploying on PASOE](../../docs/deploy-pasoe.md).

| Path | What is there |
|---|---|
| `src/AppServer/TableScopeHandler.cls` | Requests and responses |
| `src/data/TableStats.cls` | Reads the statistics from the database's virtual system tables |
| `deploy/` | PASOE settings, and the redirect from the short address to the app |
| `build.xml` | Builds `build/TableScope.war` |

## Build

Run `$DLC/bin/proant` in this folder. It needs only OpenEdge, which includes Ant and the compiler tasks. No database is needed,
because the source uses only dynamic queries.

The WAR starts as a copy of `$DLC/servers/pasoe/extras/oeabl.war`, the empty web application of your own OpenEdge installation.
It belongs to Progress, so **neither it nor a WAR made from it may be added to this repository.** The same goes for files that
Developer Studio copies from it, such as `PASOEContent/`.

The build stops if a security setting could not be changed, for example because another OpenEdge version names it differently.

## Good to know

- **Security settings:** the login model is `anonymous`. PASOE then uses fixed rules and ignores `oeablSecurity.csv`.
- **Session numbers:** the API uses `_Connect-Id`, but `_UserTableStat` uses `_Connect-Usr`. The handler translates them.
- **Tables that are not counted:** tables outside `-tablerangesize` have no statistics record. Idle ones inside it do.
- **Errors:** details go to the agent log and never to the client. PASOE itself refuses `TRACE` and non-standard methods, with an
  HTML page, before they reach the handler.

## Tests

There are no automatic tests yet, so changes are tried by hand on a PASOE instance. Use a new one, not one that others need.
