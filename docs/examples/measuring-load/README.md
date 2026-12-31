# Example: measuring the load on a database

How we found out what TableScope costs the database that it watches, and found a query that took 28 seconds on the way. You can
repeat it by hand with the scripts in this folder, or use the same steps for a program of your own.

A person asked the question, gave a realistic size from experience and made the decisions. The AI agent, Claude Code, wrote the
scripts, ran them and suggested the fix. The result is in [pull request #16](https://github.com/similegian/TableScope/pull/16).

## The steps in short

1. [Write down the question](#1-write-down-the-question), and what you will decide with the answer.
2. [Read the code](#2-read-the-code) and guess where the time goes.
3. [Build a test database](#3-build-a-test-database) that is large enough.
4. [Time the smallest part alone.](#4-time-the-smallest-part-alone)
5. [Find the cause](#5-find-the-cause) before changing anything.
6. [Compare solutions](#6-compare-solutions), in results as well as speed.
7. [Measure the whole system](#7-measure-the-whole-system) with several users.
8. [Decide, write it down and clean up.](#8-decide-write-it-down-and-clean-up)

## What you need

- OpenEdge 12.8, on a machine where nobody else needs the processors
- [Python 3](https://www.python.org/) for two of the scripts
- A copy of this repository

**Use only temporary databases and PASOE instances.** The slow query keeps a database busy for half a minute.

The commands are for the Windows command prompt, in a new, empty folder with a copy of the scripts. We have not tried them on Unix.
Set these first, in every window:

```bat
set DLC=C:\Progress\OpenEdge
set PATH=%DLC%\bin;%PATH%
```

## 1. Write down the question

[Issue #13](https://github.com/similegian/TableScope/issues/13) said what to measure and what to decide: *does the server need a
limit on how often it reads the statistics?* That tells you when you are done. Without it, there is always one more thing to measure.

The sizes were 25, 800 and 2,000 tables: small, realistic and extreme. The 800 came from a real database that a person had seen. No
AI could have known that.

## 2. Read the code

The code for one session looked for each table in `_UserTableStat` by session and table number:

```abl
FOR EACH _File ...,
    FIRST _UserTableStat OUTER-JOIN
    WHERE _UserTableStat._UserTableStat-Num  = _File._File-Number
      AND _UserTableStat._UserTableStat-Conn = 50
```

If no index has these fields, the database reads through many records for each table. That was only a guess, but it said where to
look first.

## 3. Build a test database

The tables can be empty, because TableScope reads only their counters. Create the schema and load it:

```bat
python make-schema.py 800
prodb load800 empty
_progres load800 -1 -b -p load-schema.p -param load800.df
```

Start the database in a window of its own. The range has to cover every table:

```bat
_mprosrv load800 -H localhost -S 25800 -n 200 -basetable 1 -tablerangesize 850
```

Repeat this for other sizes, with another port and range for each.

## 4. Time the smallest part alone

[`time-statistics.p`](time-statistics.p) calls the class that reads the statistics, without PASOE, HTTP or a browser. If it is slow
here, the cause cannot be any of those.

To see the problem, get the class from before the fix. Run this in the repository, with the path of your folder:

```bat
mkdir C:\measure\before\data C:\measure\after\data
git show v0.2.1:backend/oeabl/src/data/TableStats.cls > C:\measure\before\data\TableStats.cls
copy backend\oeabl\src\data\TableStats.cls C:\measure\after\data
```

Then time it, back in your folder. 50 is the user number, and nobody has to be connected with it:

```bat
_progres -db load800 -H localhost -S 25800 -b -p time-statistics.p -param "before,50,result.txt"
type result.txt
```

`-H` and `-S` matter: they connect over the network, as PASOE does in our [instructions](../../deploy-pasoe.md). With a direct
connection, reading all sessions looked five times faster.

What we measured before the fix, with a low user number:

| Tables | All sessions | One session |
|---|---|---|
| 25 | 2 ms | 6 ms |
| 800 | 64 ms | 1,362 ms |
| 2,000 | 158 ms | 8,064 ms |

**Look at how the time grows, not only at how long it is.** From 800 to 2,000 there are 2.5 times as many tables. All sessions took
2.5 times as long, which is fine. One session took 6 times as long, about 2.5 × 2.5. That means that something reads everything again
for each table. With 25 tables, nobody would have noticed.

## 5. Find the cause

[`find-cause.p`](find-cause.p) checks the guess from step 2. It lists the indexes, and times a single lookup for several user numbers:

```bat
_progres -db load800 -H localhost -S 25800 -b -p find-cause.p -param cause.txt
type cause.txt
```

```
_TableStat has an index on _TableStat-id
_UserTableStat has an index on _UserTableStat-Id
One lookup for user number 1: 0.73 ms
One lookup for user number 10: 6.88 ms
One lookup for user number 50: 33.90 ms
```

So the only index is on the record number, and the database reads the records of all earlier users first. For user 50 that is about
34 ms, for each of the 800 tables: 27 seconds. The app gives up after 10.

A calculation like this is a good check. If it does not come close to what you measured, you have not found the whole cause.

## 6. Compare solutions

The record numbers turned out to be regular: each user has one block of records, all of the same size. We tried two ways to use that,
on the same database, for user number 50:

| Solution | Time |
|---|---|
| Before | 28,048 ms |
| Look up each table by its record number | 63 ms |
| Read the block of the user in one go | 15 ms |

**Compare the results too, not only the times.** A fast query that reads the wrong user's records is worse than a slow one. All three
gave the same numbers, also when the database was started with another `-basetable` and `-usertablerangesize`.

The test that stays in the project, `ReadsTheRecordsOfTheRightSession` in
[`TableStatsTest.cls`](../../../backend/oeabl/test/TableStatsTest.cls), compares the fast way with a plain search. It does not check
the time, because that depends on the machine.

To time the fix yourself, repeat step 4 with `after` instead of `before`. When we tried these scripts, user number 50 went from
26,557 ms to 17 ms.

## 7. Measure the whole system

Now with PASOE and several people. Create an instance, connect it to the test database and deploy TableScope, as in
[Deploying on PASOE](../../deploy-pasoe.md):

```bat
pasman create -v -Z prod -p 8840 -P 8841 -s 8842 -N loadpas C:\measure\loadpas
```

[`viewers.py`](viewers.py) then acts like people who have the app open. Run it on another machine if you can, so that it does not take
processor time from the server:

```bat
python viewers.py http://<host>:8840/tablescope/web load800 --viewers 20 --interval 5
python viewers.py http://<host>:8840/tablescope/web load800 --viewers 20 --interval 5 --one-session
python viewers.py http://<host>:8840/tablescope/web load800 --viewers 20 --interval 5 --together
```

Run each one twice and ignore the first time, because PASOE is slower just after it starts.

A fast answer can still be expensive, so look at the processor time too. Run this in PowerShell on the server before and after:

```powershell
Get-Process java, _mproapsv, _mprosrv | Select-Object Name, Id, CPU
```

`CPU` is in seconds. Subtract the first value from the second and divide by the number of answers. `java` and `_mproapsv` are PASOE,
and `_mprosrv` is the database. If others are running, the `Id` tells you which are yours.

What we measured with 20 viewers, each refreshing every 5 seconds, after the fix:

| Tables | Sessions | Median | Slowest | Processor time per refresh: PASOE | Database |
|---|---|---|---|---|---|
| 800 | All | 90 ms | 140 ms | 116 ms | Under 1 ms |
| 800 | One | 69 ms | 111 ms | 117 ms | Under 1 ms |
| 2,000 | All | 134 ms | 185 ms | 142 ms | About 1 ms |
| 2,000 | One | 120 ms | 137 ms | 153 ms | Under 1 ms |

When all 20 refreshed at the same moment, the slowest answer took 0.9 seconds with 800 tables, and 2.2 with 2,000.

## 8. Decide, write it down and clean up

The answer to the question was no: the server needs no limit. The decision is in [What TableScope does](../../product.md#decisions),
and the load to expect is in [Deploying on PASOE](../../deploy-pasoe.md#load-to-expect).

Then remove everything:

```bat
C:\measure\loadpas\bin\tcman.bat stop
pasman unregister loadpas
_mprshut load800 -by
```

When the processes have ended, delete the folder.

## What went wrong

- **Two measurements ran at the same time.** Each took processor time from the other, so we threw both away.
- **A filter hid the errors.** It was meant to remove warnings of another program, but OpenEdge's messages start with `**` too. When a
  program says nothing, look at its complete output first.
- **An estimate was too high.** For 20 viewers who refresh every second, we expected 3 processors to be busy. A later measurement
  pointed to about 2. An estimate tells you what to measure, but does not replace it.

## What this does not show

- It was one small virtual machine with 2 processors. Compare your numbers with each other, not with ours.
- The tables were empty, and only 5 sessions were connected to the database.
- The slowest query ran only once per measurement. That is enough to tell 28 seconds from 15 ms, but not 15 from 17.

## Doing this with an AI agent

- **Give it what only you know,** such as realistic sizes, and what must not be touched.
- **Ask for the numbers and how they were measured,** not only for a conclusion.
- **Ask what was not tested.** The section above is as important as the results.
- **Keep the decisions.** The agent suggested the fix and advised against a limit. A person agreed to both.
