# TableScope: OpenEdge GUI for .NET

A Windows app that does the same as the [web app](../angular). It can also read the databases that its own session is connected
to, so it does not need PASOE. It is made to sit beside the app that you are testing, as a narrow window.

<p>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../../assets/screenshot-gui-dark.png">
    <img src="../../assets/screenshot-gui-light.png" width="400" alt="The Windows app as a narrow window: the controls in one row, the totals of reads, creates, updates and deletes, and a table with the counts of each database table. One table is pinned to the top and open, with the reads of three of its indexes below it, one marked (pu) for primary and unique. Two values are marked as warning and critical.">
  </picture>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="../../assets/screenshot-gui-table-only-dark.png">
    <img src="../../assets/screenshot-gui-table-only-light.png" width="400" alt="The same window with only the table, below one line with the database, the time of the last refresh and four buttons.">
  </picture>
</p>

## Build and start it

You need Windows and OpenEdge 12.8 with the compiler. In this folder, run:

```bat
%DLC%\bin\proant
```

The result is the folder `build\TableScope`. Copy it to where you want it, and start `TableScope.bat` in it. To run it on another
computer, that one needs OpenEdge 12.8 too.

For a shortcut with the icon of the app, make one to `TableScope.bat`. Then choose `TableScope.ico` from the same folder with
**Properties > Change Icon**.

To use the environment of another app, such as its database connections, run `app\tablescope.r` with its full path in place of the
start file of that app. It adds its own folder to the end of the `PROPATH`:

```bat
prowin.exe -pf C:\myapp\myapp.pf -p C:\TableScope\app\tablescope.r
```

Another program can `RUN` it too. Closing TableScope then does not end the session. The `RUN` returns when TableScope is closed, or
at once if the program already has an event loop of .NET. When the window closes, its folder is taken out of the `PROPATH` again.
Meanwhile `SESSION:MULTITASKING-INTERVAL` is 0, because with another value the window is painted very slowly.
Databases that were connected in TableScope stay connected.

In the app, add a server as set up in [Deploying on PASOE](../../docs/deploy-pasoe.md). The app adds `/api` to its base URL, and
unlike in the web app this cannot be changed.

You can also connect a database directly. There are two ways:

- With **Connect database** in the app. This opens the dialog of the OpenEdge tools. If your installation does not have it, the
  button is not there.
- When it starts. Add the parameters to the start file, or make a shortcut with them:

  ```bat
  TableScope.bat -db sports2020 -ld sports2020 -H dbhost -S 20000
  ```

The app saves pins and thresholds under the logical name (`-ld`), so keep it the same. It counts only the tables that the database
counts, see [Count every table](../../docs/deploy-pasoe.md#1-count-every-table-and-index).

## Keys

| Key | What it does |
|---|---|
| F5 | Refresh |
| F11 | Show only the table, and everything again. Escape does that too |
| F3 | Sort by the current column of the table |
| Enter | With Index activity on, show or hide the indexes of the current table. A click on its name does the same |
| Space bar | Pin the current table, or unpin it |

## Settings

They are in `%APPDATA%\TableScope\settings.json`, for all copies of the app that a user has. Each copy saves only what was changed
in it, and shows changes of the others after its next start at the latest. The app never saves a user name or password of a database.

## Change the colours

The colours are in two files in [`src/tablescope/themes`](src/tablescope/themes): `light.json` and `dark.json`. In the built app
they are in `tablescope/themes`. Change one with any text editor and start the app again. It does not have to be built again.

Colours are written as in HTML, such as `"#ffc233"`. If something in a file is wrong, the app says so when it starts. Keep a copy
of your changes, because a new version of the app comes with its own files.

| Name | What it colours |
|---|---|
| `background`, `surface` | The window, and the cards and table rows on it |
| `bar` | The rows with the controls, the headings of the table and the footer |
| `text`, `muted` | Normal and less important text. `muted` is also for the dashes instead of zeros |
| `border`, `input` | Lines and borders, and the background of fields and lists |
| `accent`, `selected` | The current tab and ticked boxes, and the selected row |
| `primary`, `secondary`, `disabled` | The main buttons, the other buttons, and the text of buttons that cannot be used now |
| `header`, `header-brand`, `header-text` | The top of the window, its title and its other texts |
| `warning`, `danger` | Messages above the screen, for example about old data |
| `reads`, `creates`, `updates`, `deletes`, `total` | The numbers in the table, and all large totals but the updates |
| `large-updates` | The large total of the updates, which can be brighter |
| `stripe-…` | The stripes above the large totals |
| `row-pinned`, `row-warning`, `row-critical` | Rows of pinned tables, and of tables with a marked value |
| `cell-warning`, `cell-critical` | The marked value itself |

A name that ends in `-text` is for the text on the colour of the same name.

Two more settings are above the colours:

- `signs` are what a narrow window writes in front of a marked value. Keep them different, because not everybody can tell the
  colours apart.
- `dark` tells which kind of theme it is, for the parts that Windows draws, such as the title bar.

To change them for everybody, run the tests too. They check that both files have the same names, and that texts are readable on
their background, with the contrast that WCAG 2.1 AA asks for.

## Where things are

| Path | What is there |
|---|---|
| `src/tablescope.p` | Starts the app. Adds its folder to the `PROPATH` if needed, then runs `src/tablescope/start.p` |
| `src/tablescope/` | What the app does, without any window |
| `src/tablescope/ui/` | The windows. They only show what the classes above say |
| `src/tablescope/themes/` | Colours |
| `deploy/` | The start file |
| `test/` | The tests |

The databases of the session are read by `api/ResponseBuilder.cls` and `data/TableStats.cls` of the [backend](../../backend/oeabl),
so both ways give the same numbers.

## Tests

The tests are only in the repository, not in the release. Run `%DLC%\bin\proant test`. It creates a small database, and presses the
buttons of the real windows. GitHub cannot run the tests, because its machines have no OpenEdge. Run them before opening a pull
request, and try changes in the real app too.

## Good to know

- **Names:** all classes are in the package `tablescope` and are compiled without a database. The compiler could mistake a name in
  the schema of a connected database for one of a class.
- **Code pages:** the session of another app may not use UTF-8. So icons must not become a `CHARACTER`, and JSON has to be parsed from a
  `LONGCHAR` that is fixed to UTF-8. The build runs the tests of the windows and of the server connection with and without UTF-8.
- **Dialogs of .NET:** `ShowDialog` has to be in a `WAIT-FOR` statement, with only variables as its parameters.
- **Errors in event handlers** have to be caught there. Otherwise they close the app.
- **Screen readers:** a label that changes is not announced. `ui/Announcer.cls` does that. .NET only allows it after `TurnOn` has run,
  before the first window.
- **Order of docked controls:** .NET changes it when a control is shown for the first time. `Theme:KeepOrder` puts it right.
- **`-ct 1`:** the app adds this to connections that are made with the dialog. Without it, a wrong port blocks the app for more than
  a minute. As a startup parameter it has no effect.
