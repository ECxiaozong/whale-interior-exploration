#!/usr/bin/env python3
"""Local, second-device observer console. No game integration or network required."""
import argparse
import json
import re
import sys
import time
from uuid import uuid4

sys.dont_write_bytecode = True
from telemetry_io import FORGE, KIT, Session, check_schema

COMMANDS = {
    "enter": ("room_enter", ("room",)), "leave": ("room_leave", ("result",)),
    "see": ("rule_seen", ("rule",)), "hint": ("hint", ("rule",)),
    "solve": ("rule_solved", ("rule",)), "reset": ("reset", ()),
    "wall": ("material", ("surface","shot","hold")), "boss": ("boss", ("part","prediction")),
    "hp": ("health", ("cause","before","after")), "end": ("session_end", ("result",))
}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("variant", choices=["godot6","forge51"])
    p.add_argument("platform", choices=["macos","windows","html5"])
    p.add_argument("build", help="short immutable build tag")
    p.add_argument("experience", choices=["new","occasional","regular","expert"])
    p.add_argument("--route", choices=["continuous","spot"], default="continuous")
    p.add_argument("--language", choices=["en","zh"], default="en")
    args = p.parse_args()
    if not re.fullmatch("[A-Za-z0-9][A-Za-z0-9_.-]{0,47}",args.build):
        p.error("invalid build tag")
    if args.variant=="forge51" and args.platform!="html5":
        p.error("forge51 requires html5")
    session = Session({r["id"] for r in json.loads(FORGE.read_text(encoding="utf-8"))["rooms"]})
    sid = "obs-"+uuid4().hex[:12]
    path = KIT / (sid+".jsonl")
    meta = {**vars(args),"source":"observer"}
    print("After consent, press Enter when play starts. Use help for commands.")
    input()
    with path.open("x", encoding="utf-8", buffering=1) as out:
        start = time.monotonic()
        paused_at, excluded = None, 0.0

        def log(event, room, data):
            now = time.monotonic() if paused_at is None else paused_at
            row = dict(v=1, sid=sid, seq=len(session.rows)+1,
                       ms=round(1000*(now-start-excluded)) if session.rows else 0,
                       room=room,event=event,data=data)
            check_schema([row])
            session.accept(row)
            out.write(json.dumps(row,separators=(",",":"))+"\n")

        log("session_start",None,meta)
        print(path)
        while not session.ended:
            try:
                words = input("> ").strip().split()
            except (EOFError,KeyboardInterrupt):
                if session.room:
                    log("room_leave",session.room,{"result":"stopped"})
                log("session_end",None,{"result":"withdrew"})
                break
            if not words:
                continue
            cmd, *values = words
            if cmd=="help":
                for name, (_, keys) in COMMANDS.items():
                    print(name, *keys)
                print("pause | resume | help")
                continue
            if cmd=="pause" and paused_at is None:
                paused_at = time.monotonic()
                continue
            if cmd=="resume" and paused_at is not None:
                excluded += time.monotonic()-paused_at
                paused_at = None
                continue
            if paused_at is not None or cmd not in COMMANDS:
                print("Paused or unknown command. Use resume or help.")
                continue
            event, names = COMMANDS[cmd]
            if len(names)!=len(values):
                print("Usage:",cmd,*names)
                continue
            data = dict(zip(names,values))
            room = data.pop("room",session.room)
            try:
                if event == "health":
                    for key in ("before","after"):
                        data[key] = int(data[key])
                log(event,None if cmd=="end" else room,data)
            except ValueError as err:
                print(err,file=sys.stderr)
    print("Saved",path)


if __name__ == "__main__":
    main()
