"""纯标准库测试。所有日志均在临时目录中生成。"""
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

sys.dont_write_bytecode = True
from summarize_playtest import MILESTONES, read_session, summarize


def record(ts, event, room="A", **fields):
    return dict(event=event, ts_ms=ts, room_id=room, **fields)


def enter(ts, room="A", oranges=(), walls=()):
    return record(ts, "room_enter", room, oranges=list(oranges), fake_walls=list(walls))


class PlaytestSummaryTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)

    def log(self, name, *events):
        path = self.root / name
        path.write_text("".join(json.dumps(e, ensure_ascii=False) + "\n" for e in events), encoding="utf-8")
        return path

    def test_lower_passage_has_its_own_finish_event(self):
        rooms = [enter(0, "A5_21"), enter(40, "A5_16")]
        self.assertNotIn("campaign_complete", read_session(self.log("upper", *rooms)).first)
        report = read_session(self.log("lower", *rooms, record(45, "campaign_complete", "A5_16")))
        self.assertEqual(report.first["campaign_complete"], (45, "A5_16"))

    def test_revisit_and_last_room_dwell_across_sessions(self):
        a = self.log("1.jsonl", enter(500), enter(2500, "B"), enter(9500), record(10500, "session_end"))
        b = self.log("2.jsonl", enter(0, "B"), record(1800, "session_end", "B"))
        report = summarize([a, b])
        first = "| B | 2 | 2 | 00:08.800 | 00:04.400 |"
        second = "| A | 1 | 2 | 00:03.000 | 00:01.500 |"
        self.assertLess(report.index(first), report.index(second))

    def test_death_causes_coordinates_and_zero_deaths(self):
        events = [record(i, "death", cause=cause, x=x, y=32) for i, (cause, x) in
                  enumerate([("acid", 16), ("acid", 31.9), ("spike", -0.1), ("ghost", 40)])]
        report = summarize([self.log("d", enter(0), *events, enter(10, "B"), record(12, "session_end", "B"))])
        self.assertIn("| A | 4 | 胃酸 2、尖刺 1、鲸魂 1 | (1, 2) 胃酸 ×2", report)
        self.assertIn("(-1, 2) 尖刺 ×1", report)
        self.assertIn("| B | 0 | — | — |", report)

    def test_first_achievements_in_time_order_for_each_session(self):
        events = [enter(0)]
        for ts, key in enumerate(reversed(MILESTONES), 1):
            event = record(ts, "ability_unlock", ability=key)
            if key.startswith("K"):
                event = record(ts, "channel_unlock", knowledge=key, channel=key)
                if key == "K3":
                    event["event"] = "knowledge_unlock"
            events.append(event)
        events += [record(8, "ability_unlock", ability="shrimp"), record(9, "session_end")]
        a = self.log("甲", *events)
        b = self.log("乙", enter(0), record(22, "ability_unlock", ability="shrimp"), record(24, "session_end"))
        report = summarize([a, b])
        offsets = [report.index(f"| 1 · 甲 | 00:00.{ts:03d} | A | {MILESTONES[k]} |")
                   for ts, k in enumerate(reversed(MILESTONES), 1)]
        self.assertEqual(offsets, sorted(offsets))
        self.assertNotIn("00:00.008 | A | 手枪虾", report)
        self.assertIn("| 2 · 乙 | 00:00.022 | A | 手枪虾 |", report)
        self.assertIn("| 2 · 乙 | 未观测到 |", report)

    def test_opportunities_include_undiscovered_and_deduplicate_per_session_room(self):
        a = self.log("a", enter(0, oranges=["1", "2"], walls=["w", "v"]),
                     record(1, "orange_collect", orange_id="1"),
                     record(2, "channel_unlock", knowledge="K14", channel="w"),
                     enter(3, "B", ["1"]), record(4, "orange_collect", "B", orange_id="1"),
                     enter(5, oranges=["1", "2"], walls=["w", "v"]),
                     record(6, "orange_collect", orange_id="1"),
                     record(7, "channel_unlock", knowledge="K14", channel="w"), record(8, "session_end"))
        b = self.log("b", enter(0, oranges=["1", "2"], walls=["w", "v"]), record(100, "session_end"))
        report = summarize([a, b])
        self.assertIn("| A | 1/4（25%） | 1/4（25%） |", report)
        self.assertIn("| B | 1/1（100%） | —（无机会） |", report)
        self.assertIn("| 全场合计 | 2/5（40%） | 1/4（25%） |", report)

    def test_truncated_last_record_and_no_session_end(self):
        path = self.log("unfinished", enter(200), record(3250, "altar_save"))
        path.write_bytes(path.read_bytes() + b'{"reason":"\xe6')
        report = summarize([path])
        self.assertIn("末行残缺", report)
        self.assertIn("为下限", report)
        self.assertIn("00:03.050", report)
        path = self.log("only-enter", enter(90))
        self.assertIn("为下限", summarize([path]))

    def test_missing_catalog_and_markdown_escape(self):
        path = self.log("raw|name", record(0, "room_enter", "A|B"), record(0, "session_end", "A|B"))
        report = summarize([path])
        self.assertIn("缺 1 场房间清单", report)
        self.assertIn(r"A\|B", report)
        self.assertIn(r"raw\|name", report)

    def test_corrupt_line_reports_file_and_line_number(self):
        path = self.log("bad.jsonl", enter(0))
        with path.open("ab") as handle:
            handle.write(b"{broken}\n")
        with self.assertRaisesRegex(ValueError, "bad.jsonl:2"):
            read_session(path)

    def test_invalid_event_sequences_and_types(self):
        for bad in [record(-1, "altar_save"), record(True, "altar_save"), record(1, "death", cause="acid"),
                    record(1, "orange_collect"), record(1, "ability_unlock", "unknown", ability="shrimp"),
                    record(1, "room_enter", oranges="bad"), {"event": "room_enter"}, [],
                    record(1, "channel_unlock", knowledge="K14")]:
            with self.subTest(bad=bad):
                with self.assertRaisesRegex(ValueError, "invalid:2"):
                    read_session(self.log("invalid", enter(0), bad))
        with self.assertRaisesRegex(ValueError, "session_end"):
            read_session(self.log("closed", enter(0), record(1, "session_end"), enter(2)))
        with self.assertRaisesRegex(ValueError, "进房"):
            read_session(self.log("empty"))

    def test_duplicate_input_and_cli(self):
        path = self.log("试玩 空格.jsonl", enter(0), record(123, "session_end"))
        with self.assertRaisesRegex(ValueError, "一次"):
            summarize([path, path])
        cmd = [sys.executable, str(Path(__file__).with_name("summarize_playtest.py"))]
        result = subprocess.run(cmd + [str(path)], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout, summarize([path]))
        result = subprocess.run(cmd + [str(self.root / "missing")], capture_output=True, text=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn("无法生成试玩复盘", result.stderr)
        self.assertEqual(result.stdout, "")


if __name__ == "__main__":
    unittest.main()
