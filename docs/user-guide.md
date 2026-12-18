# User Guide

This guide covers the Phase 0 spike app, **Disc Golf Spike**. This version tests
whether the watch can detect throws by itself from wrist motion. Everything here
is *not yet verified on the watch*: it describes how the app is written to
behave, and will be confirmed or corrected after field testing.

## Contents

- [Before you start](#before-you-start)
- [Buttons at a glance](#buttons-at-a-glance)
- [Gestures](#gestures)
- [Playing a round](#playing-a-round)
- [After the round](#after-the-round)
- [The log file](#the-log-file)
- [Known limitations](#known-limitations)

## Before you start

- **Wear the watch on your throwing wrist.** Throw detection relies on it. The app
  assumes a right-handed thrower for now.
- The app runs on the Fenix 7 Pro and the Forerunner 55. The Forerunner 55 has no
  gyroscope, so it detects throws from acceleration alone, and logs and shows no
  rotation (`0` in the log).
- Install the app on the watch (see the [README](../README.md#install-on-the-watch)).
- Wait outside until the GPS dot at the top of the screen turns green.
- Empty the log file first (see [The log file](#the-log-file)).

## Buttons at a glance

| Button | Before the round | During the round |
| --- | --- | --- |
| START (top right) | Starts the round, the recording and throw detection | Pauses the round and shows **Resume**, **Save** and **Discard** |
| BACK/LAP (bottom right) | Exits the app | At the basket: marks the basket and ends the hole |
| DOWN (bottom left) | Nothing | Undoes the last throw or basket |
| UP (middle left) | Nothing | Nothing |

Touching or swiping the screen does nothing.

## Gestures

Two gestures, each three quick bumps about a third of a second apart, with the
watch on your throwing wrist (two hip slaps are enough, but do three):

| Gesture | Meaning | Watch answers |
| --- | --- | --- |
| **Fist into palm** 3 times (the watch hand's fist into the other palm) | "I threw, count it" | Two short buzzes when it adds a throw. One short buzz when it confirms a throw the watch already counted, so nothing is added: the first bump within 20 seconds of a detected throw (30 seconds after a hard one) confirms it, and any later bump adds a throw |
| **Slap your hip** 3 times with the watch hand | "In the basket", the same as LAP | One long buzz |

The watch checks for a gesture before it decides that a motion was a throw,
so the swing into a hip slap is not counted as a throw.

## Playing a round

1. **Open the app** and wait for the GPS dot to turn green.
2. **Press START** on the first tee. The round, the recording and throw detection
   begin. The screen shows **HOLE** and **THROW** (throws on this hole) and
   nothing else.
3. **Throw.** The watch picks up the throw from your wrist and records it at the
   spot you threw from, about 2 seconds after the throw. It buzzes four times at
   full strength, lights the screen and beeps three times if the watch's alert
   tones are on.
4. **Putts: do the fist bump after every putt.** Soft putts and tap-ins are
   below the throw rule on purpose, so the rule almost never counts a throw
   that wasn't one. If the watch did catch the putt, the bump just confirms
   it. Do the same after any throw the watch didn't buzz for, before you walk
   away from where you threw: the throw is placed where you stand. A bump
   when in doubt about a drive or approach the watch did catch is not counted
   twice. A throw is confirmed only once, so after a missed putt the next
   putt's bump always counts, however quickly it comes.
5. **At the basket**, once the disc is in, press LAP or slap your hip 3 times.
   The basket is marked, the hole ends and its lap closes right away.
6. **After the last hole**, press START and choose **Save**. Save marks the
   last basket where you stand, so you don't need LAP on the last hole. If
   you do press LAP first, the activity gets a short empty lap at the end.

**Pause.** START pauses the round the way the watch's own activities do:
recording and throw detection stop, and the menu offers **Resume**, **Save** and
**Discard**. Above the menu the round's totals take turns every few seconds:
**HOLES** (the hole in play counts once it has a throw, since Save ends it),
**THROWS**, **TIME** and **DISTANCE** walked, in the watch's distance units.
BACK also resumes. **Discard** asks first; answering No brings the menu back.

**The type is recorded but not shown.** On the Fenix it comes from which way
the wrist turns during the throw: a backhand and a forehand turn it in opposite
directions. A slow, putt-like throw is taken as a backhand, and so is a throw
added with the fist bump. On the Forerunner 55, which cannot measure turning,
it is guessed from how the watch face was tilted just before the throw, and in
between is **Other**.

**Putts** are not a type. Once the basket is marked, any throw made within 33
feet of it (circle 1) counts as a putt. With GPS error, throws near 33 feet can
land on either side.

**The throw rule.** A motion counts as a throw when it stays above 2 g for at
least 0.23 seconds, peaks at 3.5 g or more, and the wrist turns faster than 400
degrees per second within half a second of it. A hole's first throw must also
spend 0.4 of its first 0.8 seconds above 2 g, so a practice swing on the tee
isn't counted; a soft first throw may be missed, so bump it in. Forehands are
too short for that, so a throw also counts when it reaches 9 g while the wrist
turns hard the forehand way, even for only 0.15 seconds. A throw that
starts within a second of a gesture is ignored, and a second throw within 2.5
seconds of the last one is ignored too. On the Forerunner 55, which cannot
measure turning, the first throw on a hole must reach 7 g and later ones 4.5 g.

On the December 8 Tamanend round this rule finds 43 of the 46 real throws (the
3 it misses are soft putts) and one false tee throw that looked like a real
one. On the December 11 backyard test it finds all 8 tee shots, forehands
included, and all 8 hip-slap baskets at 100 samples a second. Hip slaps are
very short, so at 50 samples a second, what the watch delivered on that test,
it catches about 7 of 8.

### Fixing mistakes

- **A throw counted that wasn't one**: press DOWN. It removes the most recent
  throw on the current hole. Do it before the next throw.
- **LAP pressed or hip slapped too early**: press DOWN before your next throw.
  On a new hole with no throws, DOWN takes back the basket and reopens the
  previous hole.
- **DOWN pressed by mistake**: bump the throw back in with the fist gesture, or
  press LAP again for a basket.
- **No GPS fix**: the throw or basket is still recorded, but without a position.

A long buzz from DOWN, LAP or a hip slap means there was nothing to do: nothing
to undo, or no throw on the hole yet.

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
- the raw accelerometer and gyroscope data, so the round's throws can be checked
  again after upload. It makes the file larger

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
G,61,M
O,40.1782825,-75.0336045
T,1,1,12,0,0,4,9200,40 -120 -980,1450,-z,620,1
A,1,3,140,40,30,4
H,1,3,3,43,35,4,81,1
```

| Line | Fields |
| --- | --- |
| `E` | Event (`LAUNCH`, `STARTED`, `PAUSED`, `RESUMED`, `SAVED`, `DISCARDED`), time (seconds since 1 January 1970 UTC), hole, total throws, battery %, free memory in bytes, raw sensor log on (always 1 now), motion samples per second the watch is delivering (0 until the first second of data) |
| `O` | The round's first GPS fix: latitude, longitude. Positions in other lines are whole metres east and north of it |
| `T` | A detected throw: hole, throw number, seconds since STARTED, metres east, metres north, GPS quality (0 none to 4 good), then the motion: peak acceleration (milli-g); gravity x y z just before the throw; peak rotation (deg/s); the axis of fastest rotation with its sign; time above 2 g (ms); type guess (`1` backhand, `2` forehand, `4` other) |
| `A` | A backhand added with the fist gesture: hole, throw number, seconds, metres east, metres north, GPS quality |
| `G` | A gesture: seconds, then `M` (fist bump that added a throw), `C` (fist bump that confirmed a throw already counted) or `B` (hip slap at the basket) |
| `H` | Hole ended at the basket: hole, throws on it, total throws, metres east, metres north, GPS quality, battery %, putts on the hole |
| `R` | Hole reopened with DOWN: the hole |
| `D` | Throw undone with DOWN: hole, throw number |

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
- Detection is tuned on a few rounds by one player. Putts and tap-ins need the
  fist bump.
- The gestures have only been tried in a backyard test, from recorded data. The
  live detector has not yet run on a watch.
- The hand speed is a rough estimate, not the disc's speed.
- The backhand/forehand guess has only been checked on one thrower's drives.
- On the Forerunner 55 (25 samples a second, no gyroscope) gestures are
  unreliable, and tap-ins and short putts are not detected.
- A hole can be reopened only until the next throw, and its lap stays split.
- If the app closes during a round, the round is lost.
- The log file keeps only the most recent 5 to 10 KB, about two rounds.
- Courses are not named or saved, and there is no par.
- Distances are shown in feet only, and every position is a single GPS fix. Expect
  errors of 10 to 30 feet; short distances, such as putts, are within GPS error.
