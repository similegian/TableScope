# TableScope

Shows the reads, creates, updates and deletes on each table of a running database, close to real time.

- `frontend/angular`: the web app
- `frontend/oenetgui`: the same as a Windows app in ABL, with OpenEdge GUI for .NET. It can read databases without a server
- `backend/oeabl`: the API for OpenEdge, a PASOE web handler in ABL
- `backend/java`: the API as a Java server, for several types of database: OpenEdge and PostgreSQL
- `docs/api-contract.md`: what joins the frontends and a backend. Each side can be replaced. `frontend/oenetgui` also uses the classes
  `api` and `data` of `backend/oeabl` directly
- `docs/product.md`: what the app should do, and why
- `docs/install-java.md`, `docs/deploy-pasoe.md`: how users install each backend, with the web app
- `docs/releasing.md`: how to make a release

## Rules

- Change the API contract first, then all sides and both mock servers (`docs/mock-server`, `frontend/angular/tests/e2e/fixtures`).
  Add only optional fields, unless the API version goes up.
- A mock server must not answer in a way that a real server never would.
- Never add files from OpenEdge or a built WAR, not even to a release. They belong to Progress. `backend/oeabl/build.xml` takes
  them from the user's own installation. Add no JDBC driver either: users of `backend/java` bring their own.
- Keep reading what users have saved. If a saved format has to change, raise the version in `persistence.service.ts` or
  `Settings.cls`, and convert the old data there.
- Both frontends follow `docs/product.md`. If one changes its behaviour, change the other too, or write down the difference there.
- The API has no login. Do not make it reachable from more places than it is now.
- Do not write down what the code already says. Update the documents when behaviour or a decision in them changes.

## Checks

In `frontend/angular`, run these before finishing. Add a test for every fix and feature.

```bash
npm run lint
npm run typecheck
npm test
npm run test:e2e
npm run build
```

For the ABL backend, run `$DLC/bin/proant test` in `backend/oeabl`. It needs OpenEdge, so GitHub does not run it. The tests do not
cover PASOE itself, so try changes on an instance too. Say so if either was not possible. See `backend/oeabl/README.md`.

For the Java backend, run `mvn package` in `backend/java`. With `DLC` set it also tests with a real OpenEdge database, which GitHub
cannot do. Say so if that was not possible. With `POSTGRESQL_BIN` set it tests with a real PostgreSQL database, as GitHub does. See
`backend/java/README.md`.

For the Windows app, run `%DLC%\bin\proant test` in `frontend/oenetgui`, also after changes to `api` or `data` of the backend. Press
the buttons that open dialogs in the real app too. See `frontend/oenetgui/README.md`.

## Conventions

- **Angular:** follow the guide for the installed version, `frontend/angular/node_modules/@angular/core/resources/best-practices.md`,
  and the sections on tests, styling and dialogs in `frontend/angular/README.md`.
- **Accessibility:** WCAG 2.1 AA. The browser tests check every screen with axe, in light and dark.
- **ABL:** `data/TableStats.cls` reads the database and knows nothing about HTTP or JSON. `api/ResponseBuilder.cls` builds the
  JSON answers and knows nothing about HTTP. `TableScopeHandler.cls` does the rest.
