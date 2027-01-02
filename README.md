# TableScope

<img src="assets/logo.svg" alt="TableScope logo: a database table seen through a round scope, with a green reticle over one corner" width="112" align="right">

TableScope shows what is happening on each table of a running database, in close to real
time: how many reads, creates, updates and deletes, for all sessions or a single one.
Counts are shown as changes since a baseline that you control.
For OpenEdge, it can also show the reads from each index of a table.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/screenshot-dark.png">
  <img src="assets/screenshot-light.png" alt="The monitor page: totals of reads, creates, updates and deletes above a table with the counts of each database table. One table is pinned to the top and expanded to show the reads and fields of its indexes, and two values are marked as warning and critical.">
</picture>

Its parts are joined by a small [REST API](docs/api-contract.md), so each one
can be replaced without touching the others:

| Part | Built with | Folder |
|---|---|---|
| Web app | Angular | [`frontend/angular`](frontend/angular) |
| Windows app | OpenEdge ABL (GUI for .NET) | [`frontend/oenetgui`](frontend/oenetgui) |
| Backend for OpenEdge | OpenEdge ABL (PASOE) | [`backend/oeabl`](backend/oeabl) |
| Backend for OpenEdge and PostgreSQL | Java | [`backend/java`](backend/java) |

The Windows app can also read OpenEdge databases directly, without the backend. It is made to sit beside the app that you are
testing, and can show just the table:

<p>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/screenshot-gui-dark.png">
    <img src="assets/screenshot-gui-light.png" width="400" alt="The Windows app as a narrow window: the controls in one row, the totals of reads, creates, updates and deletes, and a table with the counts of each database table. One table is pinned to the top and open, with the reads of three of its indexes below it, one marked (pu) for primary and unique. Two values are marked as warning and critical.">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="assets/screenshot-gui-table-only-dark.png">
    <img src="assets/screenshot-gui-table-only-light.png" width="400" alt="The same window with only the table, below one line with the database, the time of the last refresh and four buttons.">
  </picture>
</p>

## Try it without a database

A mock backend stands in for OpenEdge. You need Node.js; the version is pinned in
[`frontend/angular/.node-version`](frontend/angular/.node-version).

Start the mock backend from the repository root:

```bash
node docs/mock-server/server.js
```

In a second terminal, start the app:

```bash
cd frontend/angular
npm ci
npm start
```

Open <http://localhost:4200>, choose **Add server**, and enter `http://localhost:3001` as the
base URL.

## Install it

Choose one of the two servers from the [releases](https://github.com/similegian/TableScope/releases). Both include the web app, and
neither needs Node.js:

- **Java, for OpenEdge and PostgreSQL:** download `tablescope-java-<version>.zip` and follow
  [Installing the Java server](docs/install-java.md). You need Java 17 or later, and the JDBC driver of your database.
- **PASOE, for OpenEdge:** download `tablescope-pasoe-<version>.zip` and follow [Deploying on PASOE](docs/deploy-pasoe.md). You need
  OpenEdge 12.8 with PASOE.

For the Windows app, download `tablescope-oenetgui-<version>.zip` and follow [its guide](frontend/oenetgui/README.md). It needs
OpenEdge 12.8 on Windows, but no PASOE.

## Find your way around

| Path | What is there |
|---|---|
| [`docs/product.md`](docs/product.md) | What the app does, and why |
| [`docs/api-contract.md`](docs/api-contract.md) | The API between the app and a server. Start here to write another server |
| [`frontend/angular/README.md`](frontend/angular/README.md) | Developing and testing the Angular app |
| [`frontend/oenetgui/README.md`](frontend/oenetgui/README.md) | Building, using and changing the Windows app |
| [`backend/oeabl/README.md`](backend/oeabl/README.md) | Building the OpenEdge backend |
| [`backend/java/README.md`](backend/java/README.md) | Building and testing the Java backend |
| [`docs/install-java.md`](docs/install-java.md) | Installing the Java server, with the API and the app |
| [`docs/deploy-pasoe.md`](docs/deploy-pasoe.md) | Deploying the API and the app on PASOE |
| [`docs/mock-server/README.md`](docs/mock-server/README.md) | What the mock backend covers |
| [`docs/releasing.md`](docs/releasing.md) | Making a release |
| [`AGENTS.md`](AGENTS.md) | Rules for AI coding agents, useful for people too |

## Built with AI

TableScope is also an example of building an OpenEdge application with an AI coding agent. Most of the code, both ABL and Angular,
was written by [Claude Code](https://claude.com/claude-code). The ideas, the decisions and the feedback come from a person.

[`AGENTS.md`](AGENTS.md) has the rules that the agent follows, and the
[pull requests](https://github.com/similegian/TableScope/pulls?q=is%3Apr+is%3Amerged) show how changes are made and tested.

Two examples show how we work, with scripts to repeat them by hand:

- [Measuring the load on a database](docs/examples/measuring-load/README.md) follows one change from the question to the fix.
- [Testing by hand](docs/examples/testing-by-hand/README.md) shows what automatic tests cannot.

## Security

TableScope is a diagnostic tool for developers and database administrators. It is made for development and test environments, and for
use inside your own network. It only reads statistics: it never changes your database, and never shows what is in your tables.

To keep it easy to set up, it has no login. Anyone who can reach it can see table names and their activity, and who is connected: user
names, process IDs and client addresses. So:

- **Run it on a network you trust,** and do not make it reachable from the internet.
- **For shared or production servers,** put your own access control in front of the app and its API, such as a firewall or a reverse
  proxy with a login.

See also the [known limitations](docs/product.md#known-limitations).

## License

[MIT](LICENSE). Icons by others are listed in [third-party notices](THIRD-PARTY-NOTICES.md).

A WAR that you build also contains files from your OpenEdge installation. They belong to Progress and are not covered by this
license.

OpenEdge and Progress are trademarks of Progress Software Corporation. This project is not affiliated with it.
