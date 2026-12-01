"""Offline Draft 7 validation and ordered, cross-event checks for a playtest log."""
import json
from pathlib import Path
import shutil
import subprocess

KIT = Path(__file__).resolve().parent
ROOT = KIT.parent
SCHEMA = KIT / "playtest_telemetry_schema.json"
FORGE = ROOT / "鲸体关卡工坊/samples/whale-requiem-full.whaleforge.json"
GODOT_ROOMS = {f"G{i:02}" for i in range(1, 7)}


def check_schema(rows):
    schema = json.loads(SCHEMA.read_text(encoding="utf-8"))
    try:
        from jsonschema import Draft7Validator
    except ImportError:
        pass
    else:
        Draft7Validator.check_schema(schema)
        validator = Draft7Validator(schema)
        for line, row in enumerate(rows, 1):
            error = next(validator.iter_errors(row), None)
            if error:
                raise ValueError(f"line {line} {error.json_path}: {error.message}")
        return
    # Ajv is also shipped by some desktop editors. An explicit NODE_PATH takes priority.
    node = shutil.which("node")
    if not node:
        raise ValueError("Install Python jsonschema (python3 -m pip install 'jsonschema>=4,<5').")
    script = """
const fs = require('fs');
let Ajv;
try { Ajv = require('ajv'); }
catch { try { Ajv = require('/Applications/Cursor.app/Contents/Resources/app/node_modules/ajv'); }
        catch { console.error('Install Python jsonschema>=4,<5 or expose ajv via NODE_PATH.'); process.exit(2); } }
const [schema, rows] = JSON.parse(fs.readFileSync(0, 'utf8'));
const ajv = new Ajv({strict:false});
const validate = ajv.compile(schema);
for (const [i,row] of rows.entries()) {
  if (!validate(row)) { console.error('line '+(i+1)+' '+ajv.errorsText(validate.errors)); process.exit(1); }
}
"""
    run = subprocess.run([node, "-e", script], input=json.dumps([schema, rows]),
                         text=True, capture_output=True, cwd=KIT)
    if run.returncode:
        raise ValueError(run.stderr.strip())


def health_ok(data):
    before, after, cause = data["before"], data["after"], data["cause"]
    if cause == "respawn":
        return before == 0 and after == 6
    if before == 0:
        return False
    if cause == "orange":
        return before < 6 and after == min(6, before + 2)
    if cause == "altar":
        return after == 6
    if cause == "crush" and after == 0:
        return True
    steps = (2,) if cause in ("head", "acid") else (1, 2)
    return any(after == max(0, before - step) for step in steps)


class Session:
    def __init__(self, forge_rooms):
        self.forge_rooms = forge_rooms
        self.rows = []
        self.meta = {}
        self.room = None
        self.last_room = None
        self.pending = set()
        self.hp = None
        self.ended = False

    def accept(self, row):
        event, room, data = row["event"], row["room"], row["data"]
        if self.ended or row["seq"] != len(self.rows) + 1:
            raise ValueError("event after end or non-contiguous seq")
        if self.rows and row["ms"] < self.rows[-1]["ms"]:
            raise ValueError("active clock moved backwards")
        if not self.rows:
            if event != "session_start" or row["ms"] != 0:
                raise ValueError("expected session_start at 0 ms")
            if data["variant"] == "forge51" and data["platform"] != "html5":
                raise ValueError("forge51 runs in a browser")
            self.meta = data
        elif event == "room_enter":
            allowed = GODOT_ROOMS if self.meta["variant"] == "godot6" else self.forge_rooms
            if self.room or room not in allowed:
                raise ValueError(f"unexpected room entry {room}")
            self.room = room
        elif event == "session_end":
            if self.room:
                raise ValueError("close the active room first")
            if data["result"] == "coast":
                final = "G06" if self.meta["variant"] == "godot6" else "outlight"
                if self.last_room != (final, "cleared"):
                    raise ValueError("coast requires a cleared final room")
            self.ended = True
        elif not self.room or room != self.room or event == "session_start":
            raise ValueError(f"{event} outside its active room")
        elif event == "room_leave":
            self.last_room = (room, data["result"])
            self.room = None
            self.pending.clear()
            if data["result"] == "skipped":
                self.hp = None
        elif event == "rule_seen":
            if data["rule"] in self.pending:
                raise ValueError("duplicate open rule opportunity")
            self.pending.add(data["rule"])
        elif event in ("rule_solved", "hint"):
            if data["rule"] not in self.pending:
                raise ValueError("no matching rule_seen in this visit")
            if event == "rule_solved":
                self.pending.remove(data["rule"])
        elif event == "health":
            if not health_ok(data) or self.hp not in (None, data["before"]):
                raise ValueError(f"impossible half-heart transition {data}, previous {self.hp}")
            self.hp = data["after"]
        self.rows.append(row)


def read_log(path):
    def unique(pairs):
        d = dict(pairs)
        if len(d) != len(pairs):
            raise ValueError("duplicate JSON property")
        return d

    rows = []
    with path.open(encoding="utf-8") as src:
        for line, value in enumerate(src, 1):
            try:
                row = json.loads(value, object_pairs_hook=unique,
                                 parse_constant=lambda x: int(x))
            except ValueError as err:
                raise ValueError(f"line {line}: {err}") from err
            rows.append(row)
    if not rows:
        raise ValueError("empty JSONL")
    check_schema(rows)
    sessions = {}
    forge_rooms = {r["id"] for r in json.loads(FORGE.read_text(encoding="utf-8"))["rooms"]}
    for line, row in enumerate(rows, 1):
        sid = row["sid"]
        if sid not in sessions:
            sessions[sid] = Session(forge_rooms)
        try:
            sessions[sid].accept(row)
        except ValueError as err:
            raise ValueError(f"line {line} ({sid}): {err}") from err
    unfinished = [sid for sid, session in sessions.items() if not session.ended]
    if unfinished:
        raise ValueError("missing session_end: " + ", ".join(unfinished))
    return sessions
