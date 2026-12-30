# TableScope: Angular frontend

The web client for TableScope. See the [root README](../../README.md) for what the project does.

## Setup

Use the Node.js version in [`.node-version`](.node-version). With [fnm](https://github.com/Schniz/fnm):

```bash
fnm install
fnm use
npm ci
```

## Run

```bash
npm start
```

The app is served at <http://localhost:4200> and reloads as you edit. It needs a backend. Without
OpenEdge, use the [mock server](../../docs/mock-server/README.md).

`npm run start-proxy` does the same but forwards `/web` to the server in `proxy.config.json`.

## Check

| Command | What it does |
|---|---|
| `npm run lint` | ESLint |
| `npm run typecheck` | Type-checks the unit and browser tests |
| `npm test` | Unit tests (Vitest), with [coverage](docs/COVERAGE.md) |
| `npm run test:e2e` | Browser tests (Playwright) with accessibility checks, against their own mock backend |
| `npm run build` | Production build, written to `dist/` |

The browser tests run in Chromium, Firefox and WebKit (the engine of Safari), installed once with
`npx playwright install --only-shell chromium firefox webkit`. For a quicker run, choose one:
`npm run test:e2e -- --project=chromium`. They start their own
servers on ports 4210 and 3011, so `npm start` and the mock server can keep running.

GitHub Actions runs all of these on pull requests and on pushes to `main` that touch this app.

## Change the version

The version is set only in `package.json`, and the app reads it from there. This changes it, and the copy that npm
keeps in `package-lock.json`:

```bash
npm version 1.2.3 --no-git-tag-version
```

Below the version, the header shows the commit that `npm run build` was run on and its date, for example
`254c2db · 2026-12-30`. The hash ends in `-dirty` if tracked files had uncommitted changes. With
`npm start` it shows `dev` instead.

## Make a release

Change the version in a pull request. After merging it, push a tag with the same version:

```bash
git tag v1.2.3
git push origin v1.2.3
```

GitHub Actions then runs the checks, builds the zip with [`package-release.sh`](../../scripts/package-release.sh) and creates a
draft release. Try the zip on a PASOE instance before publishing it, because the backend has no automatic tests.

## Settings

The app reads `src/assets/config.json` when it starts, so it can be changed on the server without building again. It has one
setting, `apiBase`: the path between a server's base URL and the endpoints, `/api` by default. It applies to every server, so put
what differs between servers in their base URLs. The file is public, so it must not hold anything secret.

## Where things are

| Folder in `src/app` | What is there |
|---|---|
| `core/` | Services and stores. All requests go through `api.service.ts` |
| `features/` | One folder per page |
| `layout/` | Header, footer and the frame around the pages |
| `shared/` | Dialogs, error messages and number formats |

Saved values go through `persistedSignal`, or `databaseScopedSignal` for values that belong to one database. They check what they
read, because anything can be in the browser's storage.

## More

- [Deploying on PASOE](../../docs/deploy-pasoe.md)
- [What the app does, and why](../../docs/product.md)
- [API contract](../../docs/api-contract.md)
- [Showing errors](docs/unified-error.md)

## Writing unit tests

- Use the real services and fake only the server, as in `monitor-page.component.spec.ts`. Mocked services hide the bugs between them.
- Check what the user sees or what is saved, not which method was called.
- Look things up in a way that fails when they are missing. An `expect` inside an `if` can be skipped without anyone noticing.

## Styling

Shared styles live in [`src/styles.css`](src/styles.css). To keep the screens consistent:

- Take colours from the variables at the top of that file, which cover light and dark. Avoid writing colours into components.
- Mark the main action in a group `button-primary` and put it first. The others are `button-secondary`.
- Add `monitor-button` for the compact toolbar size, and use `monitor-select` for drop-downs.
- Build pages from `page`, `page__header` and `card`, and show messages with `app-unified-error`.

## Modal focus and keyboard pattern

Use this focus and keyboard contract for all modal work in this frontend:

- The default button comes first and uses `button-primary`. Other buttons use `button-secondary`.
- `Enter` presses the default button. For destructive actions that is Cancel, so removing a server takes a deliberate choice.
- Form modals (for example add/edit server, threshold rules) must focus the first interactive form control on open.
- Confirmation modals (for example remove server) must focus their default button on open.
- `Escape` should always close the active modal.
- Add or update unit tests and Playwright scenarios when modal focus or keyboard behavior changes.
