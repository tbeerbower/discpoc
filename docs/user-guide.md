# User Guide

This guide covers the Phase 0 spike app, **Disc Golf Spike**. It will grow as
features are added. Sections marked *not yet verified on the watch* describe how
the app is written to behave; they will be confirmed or corrected after field
testing.

## Contents

- [Before you start](#before-you-start)
- [Buttons at a glance](#buttons-at-a-glance)
- [Playing a round](#playing-a-round)
- [The pages](#the-pages)
- [The menu](#the-menu)
- [Pausing and resuming](#pausing-and-resuming)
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
| START (top right) | Starts the round and marks the first tee, or resumes a paused round | Marks the tee, then your lie after every throw that misses the basket |
| BACK/LAP (bottom right) | Exits the app | Marks the basket and ends the hole. On the hole summary, **UNDO** reopens the hole |
| UP (middle left) | Opens the menu | Opens the menu |
| DOWN (bottom left) | Next page | Next page |

A swipe up or a tap acts like DOWN, and a swipe down goes back one page. Tapping
the screen never marks anything; on the hole summary it closes the summary.

The screen shows a coloured bar beside each button that does something at that
moment, with a word saying what it will do (see [The pages](#the-pages)).

## Playing a round

*Not yet verified on the watch.* This flow replaced the one used for the first
field tests.

1. **Open the app.** Press START from the watch face and choose **Disc Golf Spike**.
   The screen tells you what to do next. Wait for the GPS dot to turn green.
2. **Mark the first tee.** Stand on the tee and press START. This starts the round
   and the recording. The watch gives a short buzz: the mark is stored at once,
   from the GPS position at the moment you pressed.
3. **Throw, then mark where it landed.** Walk to your disc and stand at it.
   - Not in the basket: press START to mark your lie. The data page
     shows the distance of that throw. Repeat this step.
   - In the basket: stand at the basket and press BACK/LAP. The watch marks the
     basket and ends the hole.
4. **Read the hole summary.** It shows your throws on the hole, its length from tee
   to basket, and your total for the round. Press START, DOWN or touch the screen
   to close it; it closes by itself after 30 seconds. The press only closes the
   summary, so it never marks the next tee.
5. **Pressed LAP by mistake?** Press BACK/LAP again on the summary (the yellow bar
   reads **UNDO**). The hole is reopened and the mark you just made is kept as
   your lie, so carry on with your next throw.
6. **Pressed START at the basket by mistake?** The basket is already marked, so
   don't mark it again: press UP and choose **End hole here**. The hole ends with
   your last mark as the basket and the summary appears.
7. **After holes 9, 18, 27 and so on**, the watch asks whether to play the next hole
   or **End and save**. BACK plays on.
8. **To end the round at any other time**, press UP, choose **End and save**, and
   confirm.

### Tips

- Press START while standing at your disc, not while walking up to it. You can
  move off as soon as the watch buzzes.
- Pressed START by mistake? Use **Undo last mark** in the menu.
- Closed the summary before you could undo a mistaken LAP? Choose **Undo last mark**
  in the menu before you mark the next tee. It reopens the hole the same way.
- If the watch shows **No GPS fix**, the mark was not saved. Wait for the GPS dot
  to turn green and press again.

## The pages

Press DOWN or swipe up to move through the pages: instructions, data, time, and
back to instructions. A swipe down goes back one page.

START and BACK/LAP work the same way on the instruction and data pages, so you can
stay on whichever you prefer. On the time page they return to the instruction page
without marking anything.

| Page | Shows |
| --- | --- |
| Instructions | The GPS dot, the hole number, and what to do next, for example "Make your 2nd throw, then stand at your disc and press START to mark your lie, or LAP if it's in the basket." Messages such as **No GPS fix** replace the hole number in orange |
| Data | The GPS dot, **HOLE** and **THROWS** large, and **LAST THROW** below, set slightly left of centre to leave room for the button labels |
| Time | The time of day, in the watch's 12- or 24-hour setting |

On the data page:

| Item | Meaning |
| --- | --- |
| HOLE | The hole you are playing. It goes up when you end a hole |
| THROWS | Throws marked so far on this hole. `--` until the tee is marked, then 0. Once the basket is marked it is your score for the hole |
| LAST THROW | Distance in feet of the most recent throw. `--` until the first throw is marked, and again once the next tee is marked |

Two screens replace whichever page you are on:

| Screen | When |
| --- | --- |
| Hole summary | After you end a hole: throws on the hole, its straight-line length from tee to basket, and the round total. LAP reopens the hole (**UNDO**); any other button or a touch closes it |

Beside the buttons:

| Indicator | Meaning |
| --- | --- |
| Green bar (upper right) | START does something now. On the data page a label says what: **MARK TEE**, **MARK LIE** or **RESUME** |
| Yellow bar (lower right) | BACK/LAP does something now. On the data page: **EXIT** before the round, **IN BASKET** once the tee is marked |
| Grey bar and three dots (left) | Press UP for the menu. Always shown |

On the instruction page the bars have no labels. Instead the text names the
buttons in the same colours: **START** in green and **LAP** in yellow.

A coloured bar is shown only while its button does something. There is no yellow
bar before the first throw of a hole is marked.

## The menu

Press UP on any page to open it.

| Item | What it does |
| --- | --- |
| Undo last mark | Removes the most recent mark. With no mark on the current hole yet, it reopens the hole you just ended, as long as the next tee is not marked |
| End hole here | Shown once a throw is marked. Ends the hole with your last mark as the basket, for when you marked the basket with START |
| End and save | Ends the round and saves the activity, after a confirmation |
| Resume later | Pauses the round, after a confirmation. The activity recorded so far is saved and the round is kept on the watch, so you can leave the app and continue later |
| Discard round | Ends the round without saving, after a confirmation |
| GPS mode | Switches between multi-band and GPS-only satellite modes |

Before a round starts, the menu shows only **GPS mode**, plus **Discard stored
round** if a paused or unfinished round was found.

## Pausing and resuming

*Not yet verified on the watch.*

Choose **Resume later** from the menu to pause. The screen shows **Round paused**
and the green bar reads **RESUME**. You can press BACK/LAP to leave the app. When
you open it again, press START to continue from the same hole.

The app also saves its state after every mark, so the same resume screen appears
if the app closes during a round for any other reason.

The recording does not continue across a pause. The part before the pause and the
part after it are saved as two separate activities.

To abandon a paused round instead, press UP and choose **Discard stored round**.

A round paused with an earlier version of the app cannot be resumed by this one.
Finish or discard it before installing a new build.

## After the round

*Not yet verified on the watch.*

A saved round syncs to Garmin Connect like any other activity. It should appear as
a Disc Golf activity with:

- the GPS track, time and heart rate
- one lap per hole, with a **Throws** value for each lap. A lap runs from one tee
  mark to the next, so it includes the walk to the next tee. Laps are not started
  by BACK/LAP, so that ending the round does not leave an empty last lap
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

A mark takes about 110 bytes with its `F` line, so an 18-hole round should fit in the two files. A
discarded practice round uses the same space, so empty the log again before
starting over.

### Format

```
E,STARTED,1794674000,1,0,81.5,762584,multi-band
M,8,4,1794674353,40.1782825,-75.0336045,4
F,8,4,168 -1,195 -134,97 -166,90 -396,3 -509
H,8,3,22,80.9,761504
```

| Line | Fields |
| --- | --- |
| `E` | Event (`LAUNCH`, `STARTED`, `RESUMED`, `PAUSED`, `SAVED`, `DISCARDED`, `MODE`), time, current hole, total throws, battery %, free memory in bytes, satellite mode |
| `M` | A mark: hole, mark number on the hole (`1` is the tee), time of the fix, latitude and longitude at the button press, GPS quality (0 none to 4 good) |
| `F` | Fixes after a mark, for accuracy analysis only: hole, mark number, then one pair per fix |
| `H` | Hole ended (BACK/LAP or End hole here): hole, throws on it, total throws, battery %, free memory |
| `U` | Undo: hole, marks now on it. A `U` line for the previous hole means it was reopened |

Mark 1 on a hole is the tee and each later mark is where a throw landed, so the
basket is the last `M` line for a hole before its `H` line. Logs written before
this flow was introduced used `0` for the basket instead. An `F` line holds up
to 5 fixes taken in the seconds after a mark, each written as its latitude and
longitude offset from the mark in units of 0.0000001 degree (about 1.1 cm of
latitude). They are not used for distances, and the player may already be
walking. Fixes are one second apart. In logs from before the countdown was
removed, these pairs were on the end of the `M` line, taken while the player
stood still, and the mark was their average. Times are
seconds since 1 January 1970 UTC.

## Known limitations

These apply to the spike and are expected to change in Phase 1.

- A hole can be reopened only until the next tee is marked.
- There is no way to add a penalty stroke or correct a throw count.
- There is no end-of-round summary screen on the watch.
- The log file keeps only the most recent 5 to 10 KB (see [The log file](#the-log-file)).
- Courses are not named or saved, and there is no par.
- Distances are shown in feet only.
- A paused and resumed round is saved as two activities.
- Every position is a single GPS fix, so distances are estimates. Expect errors of
  10 to 30 feet; short distances, such as putts, are within GPS error.
