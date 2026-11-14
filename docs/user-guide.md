# User Guide

This guide covers the Phase 0 spike app, **Disc Golf Spike**. It will grow as
features are added. Sections marked *not yet verified on the watch* describe how
the app is written to behave; they will be confirmed or corrected after field
testing.

## Contents

- [Before you start](#before-you-start)
- [Buttons at a glance](#buttons-at-a-glance)
- [Playing a round](#playing-a-round)
- [The screen](#the-screen)
- [The menu](#the-menu)
- [If the app closes mid-round](#if-the-app-closes-mid-round)
- [After the round](#after-the-round)
- [The log file](#the-log-file)
- [Known limitations](#known-limitations)

## Before you start

- Install the app on the watch (see the [README](../README.md#install-on-the-watch)).
- For best accuracy, wait outside until the GPS dot at the top of the screen turns
  green before starting.
- If you want the GPS log, empty the log file first (see
  [The log file](#the-log-file)).

## Buttons at a glance

| Button | Before the round | During the round |
| --- | --- | --- |
| START (top right) | Starts the round and the recording | Marks the tee, then each lie |
| BACK/LAP (bottom right) | Exits the app | Marks the basket and finishes the hole |
| DOWN (bottom left) | Shows help | Shows help for the current step |
| UP, long press (middle left) | Opens the menu | Opens the menu |

A tap on the touchscreen acts like START, and a swipe up acts like DOWN.

## Playing a round

The button flow below was used for a 9-hole field test. The screen layout, hints
and help described here were changed after that test and are *not yet verified on
the watch*.

1. **Open the app.** Press START from the watch face and choose **Disc Golf Spike**.
2. **Start the round.** Press START. The watch vibrates and the screen shows
   **HOLE 1**, with **THROW** and **LAST THROW** as `--`. Recording has begun.
3. **Mark the tee.** Stand on the tee pad and press START.
   - The watch gives a short vibration and shows **HOLD STILL** with a countdown
     from 5.
   - Stand still until a second, longer vibration. **THROW** now shows 1.
4. **Throw, then mark your lie.** Walk to your disc, stand behind it and press
   START. After the hold-still countdown, **THROW** goes up by one and **LAST
   THROW** shows the distance of the throw you just made.
5. **Repeat** step 4 for each throw, including putts.
6. **Finish the hole.** When the disc is in the basket, stand at the basket and
   press BACK/LAP. After the countdown, **LAST THROW** shows the distance of the
   final throw, **HOLE** goes up by one, and the hint line shows your score for
   the hole you just finished (for example **Hole 8: 3 throws**).
7. **End the round.** Long-press UP, choose **End and save**, and confirm.

The number under **THROW** is the throw you are on. When you hole out, it is your
score for the hole.

### Tips

- Stay put for the whole countdown. If you walk off early, the mark is averaged
  along your path and the distance will be wrong.
- If you press BACK/LAP before marking the tee, the watch shows **Mark the tee
  first** and does nothing.
- If the watch shows **No GPS fix**, the mark was not saved. Wait for the GPS dot
  to turn green and press again.

## The screen

| Item | Meaning |
| --- | --- |
| GPS dot (top) | Green: usable or better. Yellow: poor. Red: no usable fix |
| HOLE | The hole you are playing. It goes up only when a basket is marked |
| THROW | The throw you are on. `--` until the tee is marked |
| LAST THROW | Distance in feet of the last completed throw. `--` at the start of the round and again once the next tee is marked |
| HOLD STILL | Replaces LAST THROW while a mark is being taken; counts down from 5 |
| Hint lines (bottom) | What the buttons do right now, or a message such as **No GPS fix** |
| Blue bar and **?** (lower left) | Marks the DOWN button, which shows help |

### Help

Press DOWN at any time for a fuller explanation of the current step, for example
"Stand on the tee pad for hole 3 and press START to mark it before your first
throw." Press any button to close it.

## The menu

Long-press UP to open it.

| Item | What it does |
| --- | --- |
| Undo last throw | Removes the most recent throw on the current hole |
| End and save | Ends the round and saves the activity, after a confirmation |
| Discard round | Ends the round without saving, after a confirmation |
| GPS mode | Switches between multi-band and GPS-only satellite modes |

Before a round starts, the menu shows only **GPS mode**, plus **Discard stored
round** if an unfinished round was found.

## If the app closes mid-round

*Not yet verified on the watch.*

The app saves its state after every mark. If it closes during a round, open it
again: the screen shows the hole you were on and **Resume: START**. Press START to
continue from the same hole and throw number.

The recording itself does not continue across a restart. A resumed round starts a
new activity recording, so the saved activity covers only the part after the
resume.

To abandon the stored round instead, long-press UP and choose **Discard stored
round**.

## After the round

*Not yet verified on the watch.*

A saved round syncs to Garmin Connect like any other activity. It should appear as
a Disc Golf activity with:

- the GPS track, time and heart rate
- one lap per hole, with a **Throws** value for each lap
- a **Total Throws** value in the activity summary

The per-throw distances are not yet in the activity. For the spike they can only be
worked out from the log file.

## The log file

The app writes a short line of text for every event. To capture it on the watch,
create an empty file named `discpoc.TXT` in the watch's `GARMIN/APPS/LOGS` folder
(create `LOGS` if it does not exist).

**The watch limits the log to about 5 KB.** When the file passes that size the
watch renames it to `discpoc.BAK`, replacing any earlier `.BAK`, and starts a new
`discpoc.TXT`. So only the most recent 5 to 10 KB survive, and the limit cannot be
raised. To keep a whole round:

1. Before the round, replace `discpoc.TXT` with an empty file and delete
   `discpoc.BAK`.
2. After the round, copy **both** `discpoc.TXT` and `discpoc.BAK` to your computer
   with OpenMTP. The `.BAK` file holds the earlier part.

A mark takes about 90 bytes, so an 18-hole round should fit in the two files. A
discarded practice round uses the same space, so empty the log again before
starting over.

### Format

```
E,STARTED,1794674000,1,0,81.5,762584,multi-band
M,8,2,1794674353,40.1782825,-75.0336045,4,168 -1,195 -134,97 -166,90 -396,3 -509
H,8,3,22,80.9,761504
```

| Line | Fields |
| --- | --- |
| `E` | Event (`LAUNCH`, `STARTED`, `RESUMED`, `SAVED`, `DISCARDED`, `MODE`), time, current hole, total throws, battery %, free memory in bytes, satellite mode |
| `M` | A mark: hole, throw (`0` is the basket), time of the last fix, latitude and longitude at the button press, worst GPS quality (0 none to 4 good), then one pair per captured fix |
| `H` | Hole completed: hole, throws on it, total throws, battery %, free memory |
| `U` | Undo: hole, throws now marked on it |

Mark *n* on a hole is where throw *n* was made from, so mark 1 is the tee. Each
pair at the end of an `M` line is one fix from the hold-still window, written as
its latitude and longitude offset from the button-press position in units of
0.0000001 degree (about 1.1 cm of latitude). Fixes are one second apart. Times are
seconds since 1 January 1970 UTC.

## Known limitations

These apply to the spike and are expected to change in Phase 1.

- A completed hole cannot be undone.
- There is no way to add a penalty stroke or correct a throw count.
- There is no end-of-round summary screen on the watch.
- The log file keeps only the most recent 5 to 10 KB (see [The log file](#the-log-file)).
- Courses are not named or saved, and there is no par.
- Distances are shown in feet only.
- A stray tap on the touchscreen marks a throw, and a swipe up opens help.
- Short distances, such as putts, are within GPS error and should be read as
  approximate.
