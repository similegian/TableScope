# TableScope

<img src="assets/logo.svg" alt="TableScope logo: a database table seen through a round scope, with a green reticle over one corner" width="112" align="right">

TableScope shows what is happening on each table of a running database, in close to real
time: how many reads, creates, updates and deletes, for all sessions or a single one.
Counts are shown as changes since a baseline that you control.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/screenshot-dark.png">
  <img src="assets/screenshot-light.png" alt="The monitor page: totals of reads, creates, updates and deletes above a table with the counts of each database table. One table is pinned to the top, and two values are marked as warning and critical.">
</picture>

It has two parts, joined by a small [REST API](docs/api-contract.md), so either one
can be replaced without touching the other:

| Part | Built with | Folder |
|---|---|---|
| Frontend | Angular | [`frontend/angular`](frontend/angular) |
| Backend | OpenEdge ABL (PASOE) | [`backend/oeabl`](backend/oeabl) |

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

Download `tablescope-pasoe-<version>.zip` from the [releases](https://github.com/similegian/TableScope/releases) and follow
[Deploying on PASOE](docs/deploy-pasoe.md). You need OpenEdge 12.8 with PASOE, but not Node.js.

## Find your way around

| Path | What is there |
|---|---|
| [`docs/product.md`](docs/product.md) | What the app does, and why |
| [`docs/api-contract.md`](docs/api-contract.md) | The API between the app and a server. Start here to write another server |
| [`frontend/angular/README.md`](frontend/angular/README.md) | Developing and testing the Angular app |
| [`backend/oeabl/README.md`](backend/oeabl/README.md) | Building the OpenEdge backend |
| [`docs/deploy-pasoe.md`](docs/deploy-pasoe.md) | Deploying the API and the app on PASOE |
| [`docs/mock-server/README.md`](docs/mock-server/README.md) | What the mock backend covers |
| [`docs/releasing.md`](docs/releasing.md) | Making a release |
| [`AGENTS.md`](AGENTS.md) | Rules for AI coding agents, useful for people too |

## Built with AI

TableScope is also an example of building an OpenEdge application with an AI coding agent. Most of the code, both ABL and Angular,
was written by [Claude Code](https://claude.com/claude-code). The ideas, the decisions and the feedback come from a person.

[`AGENTS.md`](AGENTS.md) has the rules that the agent follows, and the
[pull requests](https://github.com/similegian/TableScope/pulls?q=is%3Apr+is%3Amerged) show how changes are made and tested.

[Measuring the load on a database](docs/examples/measuring-load/README.md) follows one change from the question to the fix, with scripts
to repeat it by hand.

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
