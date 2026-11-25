#!/usr/bin/env python3
"""Reads a disc golf round from a Disc Golf Spike activity file (.fit).

The watch app writes its own fields into the activity file (see the comment
at the top of discpoc/source/Spike.mc):

  record:                hole, hole_throws, throw_type, throw_lat, throw_lon
  lap:                   hole, throws, putts
  session:               total_throws, total_putts

A throw is a record where hole_throws goes up. It was thrown from throw_lat
and throw_lon, the position the watch had when it recorded the throw; records
can be several seconds apart, so the record's own position may be later. Where hole_throws goes down, the hole's latest throws were
removed (discarded or deleted). This script is the reference for reading
rounds, for example in a web app.

Usage: fit_round.py ROUND.fit [--json]

Standard library only. Handles plain FIT files: normal and compressed
timestamp headers, developer fields, little- and big-endian definitions.
"""
import json
import math
import struct
import sys

FIT_EPOCH = 631065600  # 1989-12-31 00:00:00 UTC in Unix seconds
SEMI_TO_DEG = 180.0 / 2 ** 31
TYPES = {1: "backhand", 2: "forehand", 4: "other"}
ADDED_FLAG = 16

# base type id -> (struct code, size, invalid value)
BASE = {
    0x00: ("B", 1, 0xFF), 0x01: ("b", 1, 0x7F), 0x02: ("B", 1, 0xFF),
    0x83: ("h", 2, 0x7FFF), 0x84: ("H", 2, 0xFFFF), 0x85: ("i", 4, 0x7FFFFFFF),
    0x86: ("I", 4, 0xFFFFFFFF), 0x07: ("s", 1, None), 0x88: ("f", 4, None),
    0x89: ("d", 8, None), 0x0A: ("B", 1, 0x00), 0x8B: ("H", 2, 0x0000),
    0x8C: ("I", 4, 0x00000000), 0x0D: ("B", 1, 0xFF), 0x8E: ("q", 8, None),
    0x8F: ("Q", 8, None), 0x90: ("Q", 8, None),
}

MESG_LAP, MESG_RECORD, MESG_SESSION = 19, 20, 18
MESG_DEV_ID, MESG_FIELD_DESC = 207, 206


def _value(raw, base_type, endian):
    code, size, invalid = BASE.get(base_type, ("B", 1, None))
    if code == "s":
        return raw.split(b"\0", 1)[0].decode("utf-8", "replace")
    n = len(raw) // size
    if n == 0:
        return None
    vals = struct.unpack(endian + code * n, raw[: n * size])
    vals = [None if v == invalid else v for v in vals]
    return vals[0] if n == 1 else vals


def read_messages(path):
    """Yields (global message number, {field: value}) for every data message.

    Native fields are keyed by number; developer fields by their name."""
    data = open(path, "rb").read()
    header_size = data[0]
    data_size = struct.unpack("<I", data[4:8])[0]
    pos, end = header_size, header_size + data_size
    defs = {}
    dev_types = {}  # (dev index, field number) -> (name, base type)
    last_ts = 0
    while pos < end:
        header = data[pos]
        pos += 1
        compressed_ts = None
        if header & 0x80:
            local = (header >> 5) & 0x3
            offset = header & 0x1F
            ts = (last_ts & ~0x1F) + offset
            if offset < (last_ts & 0x1F):
                ts += 0x20
            last_ts = compressed_ts = ts
        else:
            local = header & 0xF
            if header & 0x40:
                endian = "<" if data[pos + 1] == 0 else ">"
                gmsg = struct.unpack(endian + "H", data[pos + 2:pos + 4])[0]
                nfields = data[pos + 4]
                pos += 5
                fields = [tuple(data[pos + 3 * i:pos + 3 * i + 3]) for i in range(nfields)]
                pos += 3 * nfields
                dev = []
                if header & 0x20:
                    ndev = data[pos]
                    pos += 1
                    dev = [tuple(data[pos + 3 * i:pos + 3 * i + 3]) for i in range(ndev)]
                    pos += 3 * ndev
                defs[local] = (endian, gmsg, fields, dev)
                continue
        endian, gmsg, fields, dev = defs[local]
        msg = {}
        for num, size, base_type in fields:
            msg[num] = _value(data[pos:pos + size], base_type, endian)
            pos += size
        for num, size, dev_index in dev:
            name, base_type = dev_types.get((dev_index, num), ("dev_%d_%d" % (dev_index, num), 0x0D))
            msg[name] = _value(data[pos:pos + size], base_type, endian)
            pos += size
        if gmsg == MESG_FIELD_DESC:
            # 0 developer_data_index, 1 field_definition_number,
            # 2 fit_base_type_id, 3 field_name
            dev_types[(msg.get(0), msg.get(1))] = (msg.get(3), msg.get(2))
        if 253 in msg and msg[253] is not None:
            last_ts = msg[253]
        elif compressed_ts is not None:
            msg[253] = compressed_ts
        yield gmsg, msg


def _feet(a, b):
    if None in (a["lat"], a["lon"], b["lat"], b["lon"]):
        return None
    lat = math.radians((a["lat"] + b["lat"]) / 2)
    dy = (b["lat"] - a["lat"]) * 110574.0
    dx = (b["lon"] - a["lon"]) * 111320.0 * math.cos(lat)
    return math.hypot(dx, dy) * 3.28084


def read_round(path):
    """Returns the round as a dict of holes, throws and totals."""
    throws = {}   # hole -> list of throws
    laps = []
    session = {}
    position = (None, None)
    prev = {}     # hole -> throw count at the last record
    for gmsg, m in read_messages(path):
        if gmsg == MESG_RECORD:
            lat, lon = m.get(0), m.get(1)
            if lat is not None and lon is not None:
                position = (lat * SEMI_TO_DEG, lon * SEMI_TO_DEG)
            hole, count, type_code = m.get("hole"), m.get("hole_throws"), m.get("throw_type")
            if hole is None or count is None:
                continue
            listed = throws.setdefault(hole, [])
            before = prev.get(hole, len(listed))
            if count > before:
                lat, lon = position
                if "throw_lat" in m:
                    tlat, tlon = m.get("throw_lat"), m.get("throw_lon")
                    lat = tlat * SEMI_TO_DEG if tlat is not None else None
                    lon = tlon * SEMI_TO_DEG if tlon is not None else None
                for _ in range(count - before):
                    code = type_code or 0
                    listed.append({
                        "time": (m[253] + FIT_EPOCH) if m.get(253) is not None else None,
                        "lat": lat, "lon": lon,
                        "type": TYPES.get(code & ~ADDED_FLAG, "unknown"),
                        "added": bool(code & ADDED_FLAG),
                    })
            elif count < before:
                del listed[count:]
            prev[hole] = count
        elif gmsg == MESG_LAP:
            laps.append({
                "hole": m.get("hole"), "throws": m.get("throws"), "putts": m.get("putts"),
                "end_lat": m[5] * SEMI_TO_DEG if m.get(5) is not None else None,
                "end_lon": m[6] * SEMI_TO_DEG if m.get(6) is not None else None,
                "end_time": (m[253] + FIT_EPOCH) if m.get(253) is not None else None,
            })
        elif gmsg == MESG_SESSION:
            session = {"total_throws": m.get("total_throws"), "total_putts": m.get("total_putts"),
                       "start_time": (m[2] + FIT_EPOCH) if m.get(2) is not None else None}
    holes = []
    for number in sorted(throws):
        listed = throws[number]
        if not listed:
            continue
        # The basket is where the hole's last lap ended (LAP is pressed there).
        lap = next((l for l in reversed(laps) if l["hole"] == number), None)
        basket = {"lat": lap["end_lat"], "lon": lap["end_lon"]} if lap else {"lat": None, "lon": None}
        for i, t in enumerate(listed):
            nxt = listed[i + 1] if i + 1 < len(listed) else basket
            t["feet"] = _feet(t, nxt)
            to_basket = _feet(t, basket)
            t["putt"] = to_basket is not None and to_basket <= 33.0
        holes.append({
            "hole": number, "throws": listed, "basket": basket,
            "putts": sum(1 for t in listed if t["putt"]),
            "lap_throws": lap["throws"] if lap else None, "lap_putts": lap["putts"] if lap else None,
        })
    return {"session": session, "laps": laps, "holes": holes}


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    r = read_round(sys.argv[1])
    if "--json" in sys.argv:
        json.dump(r, sys.stdout, indent=1)
        print()
        return
    print("Session:", r["session"])
    print("Laps:")
    for l in r["laps"]:
        print("  hole %-4s throws %-4s putts %-4s" % (l["hole"], l["throws"], l["putts"]))
    if not r["holes"]:
        print("No per-throw data (made before the app wrote it).")
    for h in r["holes"]:
        print("Hole %d: %d throws, %d putts" % (h["hole"], len(h["throws"]), h["putts"]))
        for i, t in enumerate(h["throws"], 1):
            feet = "--" if t["feet"] is None else "%.0f ft" % t["feet"]
            print("  %d. %-8s%s %7s%s" % (i, t["type"], " (added)" if t["added"] else "",
                                         feet, "  putt" if t["putt"] else ""))


if __name__ == "__main__":
    main()
