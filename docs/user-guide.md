# User Guide

This guide covers the Phase 0 spike app, **Disc Golf Spike**. This version tests
whether the watch can detect throws by itself from wrist motion. Everything here
is *not yet verified on the watch*: it describes how the app is written to
behave, and will be confirmed or corrected after field testing.

## Contents

- [Before you start](#before-you-start)
- [Buttons at a glance](#buttons-at-a-glance)
- [Playing a round](#playing-a-round)
- [The pages](#the-pages)
- [The menu](#the-menu)
- [After the round](#after-the-round)
- [The log file](#the-log-file)
- [Known limitations](#known-limitations)

## Before you start

- **Wear the watch on your throwing wrist.** Throw detection relies on it. The app
  assumes a right-handed thrower for now.
- The app runs on the Fenix 7 Pro and the Forerunner 55. The Forerunner 55 has no
  gyroscope, so it detects throws from acceleration alone, and logs and shows no
  rotation (`0` in the log, `--` on the Throws page).
- Install the app on the watch (see the [README](../README.md#install-on-the-watch)).
- Wait outside until the GPS dot at the top of the screen turns green.
- Empty the log file first (see [The log file](#the-log-file)).

## Buttons at a glance

| Button | Before the round | During the round |
| --- | --- | --- |
| START (top right) | Starts the round, the recording and throw detection | Adds a throw the watch missed, where you are standing |
| BACK/LAP (bottom right) | Exits the app | At the basket: marks the basket and ends the hole |
| UP (middle left) | Opens the menu | Opens the menu |
| DOWN (bottom left) | Next page | Next page |

A swipe up or a tap acts like DOWN, and a swipe down goes back one page. Touching
the screen never adds a throw.

## Playing a round

1. **Open the app** and wait for the GPS dot to turn green.
2. **Press START** on the first tee. The round, the recording and throw detection
   begin.
3. **Throw.** The watch picks up the throw from your wrist and records it at the
   spot you threw from. It buzzes four times at full strength, lights the
   screen, beeps three times if the watch's alert tones are on, and shows
   **Throw n detected**. There is nothing to answer. If it wasn't a throw,
   remove it with **Delete last throw** in the menu (see
   [Fixing mistakes](#fixing-mistakes)).
4. **Missed throw?** If the watch didn't buzz, press START. It adds a backhand
   where you are standing. So press it before you walk away
   from where you threw. Add tap-ins this way, and on the Forerunner 55 short
   putts too.
5. **At the basket**, once the disc is in, stand by the basket and press
   BACK/LAP. The basket is marked, the hole ends and its lap closes right away.
   The data page shows the next hole, with a message such as **Hole 3: 4 throws,
   2 putts**.
6. **On the last hole, don't press LAP.** At the basket, press UP, choose **End
   and save**, and answer **Yes** to **Save round?**. That marks the last basket
   and saves the round; nothing is saved until you answer Yes. If you press LAP
   first, the activity gets a short empty lap at the end, and if a throw is
   detected after that LAP, delete it first or it becomes an extra hole.

**The type is recorded but not shown when a throw is detected.** It is guessed
from how the watch face was tilted just before the throw:
tilted one way for a backhand, the other way for a forehand, and in between is
**Other**. On the Fenix, a slow, putt-like throw is taken as a backhand. The
guess shows on the Throws page and in the log.

**Putts** are not a type. Once the basket is marked, any throw made within 33
feet of it (circle 1) counts as a putt. With GPS error, throws near 33 feet can
land on either side.

A spike counts as a throw when it stays above 2 g for at least 0.23 seconds (0.4
seconds for a hole's first throw, so a practice swing on the tee isn't counted) and
the wrist turns at 800 degrees per second or more, or reaches 3 g while turning
at 350 or more. That catches drives, approaches and most putts. It ignores
quick wrist flicks, steps and follow-throughs, and jolts with little turning,
such as setting your bag down. Tap-ins move the wrist no more than walking
does, so add them with START. A soft tee shot on a short hole may also be missed;
add it with START too, so the next throw is judged as a later one. On the Forerunner 55, which
cannot measure turning, the first throw on a hole must reach 7 g: drives do,
but jogging doesn't. Later throws on the hole need only 4.5 g, which catches
longer putts but not tap-ins or short putts. Jogging can reach 4.5 g, so after
the first throw a jog may be detected; delete it from the menu. After a throw the watch ignores motion for 5 seconds, so a hitch in your run-up or
your follow-through is not counted as a second throw.

### Fixing mistakes

- **A throw counted that wasn't one**: use **Delete last throw** in the menu.
  It removes the most recent throw on the current hole, so do it before the
  next throw. Don't press LAP for this: LAP always ends the hole.
- **A throw removed by mistake**: press START to add it back where you stand.
- **LAP pressed too early**: choose **Reopen hole** in the menu before your next
  throw.
- **No GPS fix**: the throw or basket is still recorded, but without a position,
  so distances that depend on it show `--`.

## The pages

Press DOWN, swipe up or tap the screen to switch between the two pages.

| Page | Shows |
| --- | --- |
| Data | The GPS dot, **HOLE** and **THROWS** (on this hole) large, the round **Total** below, and messages in orange at the top |
| Throws | The throws on the current hole, or on the hole just ended until your next throw: number, type (**Putt** for a throw within 33 feet of the basket, once it is marked), distance and peak wrist rotation. Up to the last 6 are shown |

A throw's distance runs from where it was thrown to where the next one was thrown,
or to the basket for the last throw of a hole. So it shows `--` until that next
point is known. The rotation, in degrees per second, is the fastest the wrist
turned during the throw.

Beside the buttons:

| Indicator | Meaning |
| --- | --- |
| Green bar (upper right) | **START** before the round, **ADD THROW** during it |
| Yellow bar (lower right) | **EXIT** before the round, **END HOLE** once the hole has a throw |
| Grey bar and three dots (left) | Press UP for the menu. Always shown |

## The menu

Press UP on either page to open it.

| Item | What it does |
| --- | --- |
| Delete last throw | Shown when the current hole has a throw. Removes the most recent one |
| Reopen hole *n* | Shown after a hole ends, until the next throw. Undoes the LAP |
| End and save | After a confirmation, ends the current hole if it has throws (marking the basket where you stand) and saves the activity |
| Discard round | Ends the round without saving, after a confirmation |
| Raw sensor log | Before the round only. On (the default) records the raw accelerometer and gyroscope data in the activity file, for working out throw detection later |

Builds made for the simulator also have **Simulate throw**, which fakes a
detected throw. It is not in the watch build.

## After the round

A saved round syncs to Garmin Connect as a Disc Golf activity with:

- the GPS track, time and heart rate
- one lap per hole, with **Hole**, **Throws** and **Putts** values. A lap runs
  from one LAP press to the next, so it includes the walk to the tee before the
  hole, and it ends at the basket. A reopened hole is split over two laps, each
  counting only its own throws
- **Total Throws** and **Total Putts** in the activity summary
- every throw: each second of the recording also stores the hole, the throws on
  it so far and the type of its latest throw. A throw is where that count goes
  up, so its time and position are known. Garmin Connect doesn't show these
  values, but other software can read them from the original file
- with **Raw sensor log** on, the raw motion data. It makes the file larger

To get the original file, use Export Original in Garmin Connect, or copy it
from the watch's `GARMIN/Activity` folder. `tools/fit_round.py` in this repository
reads a round from it, hole by hole and throw by throw, with distances and
putts; add `--json` for machine-readable output. Activities from before
November 25, 2026 have only the per-lap throw counts.

The motion measurements behind each throw are in the log file.

## The log file

The app writes a short line of text for every event. To capture it, create an
empty file named `discpoc.TXT` in the watch's `GARMIN/APPS/LOGS` folder (create
`LOGS` if it does not exist).

**The watch limits the log to about 5 KB.** When the file passes that size the
watch renames it to `discpoc.BAK`, replacing any earlier `.BAK`, and starts a new
`discpoc.TXT`. So only the most recent 5 to 10 KB survive. To keep a whole round:

1. Before the round, replace `discpoc.TXT` with an empty file and delete
   `discpoc.BAK`.
2. After the round, copy **both** files to your computer with OpenMTP.

An 18-hole round takes about 3 KB, so it fits even if the file rolls over once
during it. The raw sensor log in the activity file is the backup.

### Format

```
E,STARTED,1794674000,1,0,81.5,762584,1,100
O,40.1782825,-75.0336045
T,1,1,12,0,0,4,9200,40 -120 -980,1450,-z,620,1
N,61,3300,420,30
A,1,3,140,40,30,4
H,1,3,3,43,35,4,81,1
```

| Line | Fields |
| --- | --- |
| `E` | Event (`LAUNCH`, `STARTED`, `SAVED`, `DISCARDED`), time (seconds since 1 January 1970 UTC), hole, total throws, battery %, free memory in bytes, raw sensor log on (1) or off (0), motion samples per second the watch is delivering (0 until the first second of data) |
| `O` | The round's first GPS fix: latitude, longitude. Positions in other lines are whole metres east and north of it |
| `T` | A detected throw: hole, throw number, seconds since STARTED, metres east, metres north, GPS quality (0 none to 4 good), then the motion: peak acceleration (milli-g); gravity x y z just before the throw; peak rotation (deg/s); the axis of fastest rotation with its sign; time above 2 g (ms); type guess (`1` backhand, `2` forehand, `4` other) |
| `A` | A backhand added with START: hole, throw number, seconds, metres east, metres north, GPS quality |
| `N` | A spike of at least 3 g (or 700 deg/s) that didn't count as a throw: seconds, peak acceleration, peak rotation, time above 2 g. At most one every 5 seconds |
| `H` | Hole ended at the basket: hole, throws on it, total throws, metres east, metres north, GPS quality, battery %, putts on the hole |
| `R` | Hole reopened: the hole |
| `D` | Throw deleted: hole, throw number |

Empty positions mean there was no GPS fix. Motion values are in the watch's own
axes. The gravity vector shows which way the watch face pointed just before the
throw.

Logs before December 2, 2026 also have a `C` line after each `T`, saying how
its question was answered. Logs before November 25, 2026 use epoch times, latitude and longitude in every
line, a type in `C` and more motion fields; older ones use `M`, `F` and `U`
lines for button marks. See the git history for those formats.

## Known limitations

These apply to the spike and are expected to change.

- The watch must be on the throwing wrist, and right-handed throwing is assumed.
- Detection is tuned on a few rounds by one player. Expect the odd practice
  swing to count, and tap-ins to need START.
- The hand speed is a rough estimate, not the disc's speed.
- The backhand/forehand guess has only been checked on one thrower's drives.
- On the Forerunner 55, tap-ins and short putts are not detected and must be
  added with START.
- A hole can be reopened only until the next throw, and its lap stays split.
- There is no pause and resume. If the app closes during a round, the round is
  lost.
- The log file keeps only the most recent 5 to 10 KB, about two rounds.
- Courses are not named or saved, and there is no par.
- Distances are shown in feet only, and every position is a single GPS fix. Expect
  errors of 10 to 30 feet; short distances, such as putts, are within GPS error.
