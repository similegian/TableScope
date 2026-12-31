# Example: testing by hand what automatic tests cannot show

TableScope has several hundred automatic tests. Before the first release of the Windows app, a person still tried it by hand. These
are the cases, and why they matter. You can repeat them with the script in this folder and the [mock server](../../mock-server/README.md), or use the
same idea for a program of your own.

The AI agent, Claude Code, prepared each case and wrote down what should happen. A person did it in the real app and said what they
saw.

## Why by hand

The automatic tests use a fake server that answers at once, and most of them press the buttons from code. They cannot tell:

- whether a window freezes while it waits
- what a screen reader really says
- whether something is missing that nobody thought of

The last one happened here. While watching a session end, the tester asked how *new* sessions get into the list. With auto-refresh on
and all sessions shown, they did not. That became [issue #29](https://github.com/similegian/TableScope/issues/29).

## Write down what should happen first

Do that before you start the app. Otherwise it is easy to accept whatever you see. The tables below have an *Expected* column for
that reason.

Make each case easy to start and to stop, and make sure that it cannot damage anything. The scripts here only read.

## 1. A session that ends

A database gives the number of an ended session to a new one. So when the selected session ends, the app must not go on with that
number.

You need a `sports2020` database that is running, and OpenEdge on Windows. In this folder, with your own host and port:

```bat
%DLC%\bin\prowin.exe -p busy-session.p -db sports2020 -ld sports2020 -H localhost -S 20000
```

A small window shows the number of its session. It reads all customers every second.

| Do this | Expected |
|---|---|
| Refresh, and choose that session in the list | Only the activity of that session |
| Set auto-refresh to 3 seconds | The reads of `Customer` keep growing |
| Close the small window | At the next refresh the app returns to all sessions |

## 2. A slow server

The mock server can wait before it sends the activity. The time is in seconds:

```bash
node docs/mock-server/server.js --delay 5
```

Add `http://localhost:3001` as a server in the app, and open one of its databases.

| Do this | Expected |
|---|---|
| Refresh with `--delay 5` | The app says that it is loading, and the numbers come after 5 seconds |
| Meanwhile, move the window and type in the filter | Nothing freezes |
| Set auto-refresh to 3 seconds | The numbers still arrive, although each answer takes longer than that |
| Start the server again with `--delay 20`, and refresh | After 10 seconds: "The server did not answer in time." The last numbers stay, marked as stale |

## 3. A screen reader

Turn on Narrator in Windows with Ctrl + Win + Enter, and turn auto-refresh off in the app.

| Do this | Expected |
|---|---|
| Press F5 in the Windows app | "Last updated" and the time |
| Set auto-refresh to 3 seconds and wait | Nothing at each refresh |
| Stop the server, and refresh | The error message |

In the Windows app, a test had shown that nothing would have been read at first: OpenEdge starts .NET without that feature. Listening
to it was the only way to know how the fix sounds.

## 4. The dialogs

They are drawn by Windows, so press the real buttons: add, edit and remove a server and a threshold, export the table, and connect
and disconnect a database.
