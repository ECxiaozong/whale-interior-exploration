#!/usr/bin/env python3
"""黑盒回归：真实仓库只读，写入用例仅操作本目录下的临时副本。"""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.dont_write_bytecode = True
import ci_verify_all as ci
import sync_assets_to_builds as sync

HERE = Path(__file__).resolve().parent
MAP = 'asset_sync_map.json'
TOOL = 'sync_assets_to_builds.py'
PHYSICS = '99_历史归档与废弃原型/技术验证_Godot与数值标定/physics_calibrated.json'
SPRITE = '02_权威美术与音频资产/美术精灵动画帧包/hippo_base_sheet.png'
LAB = '99_历史归档与废弃原型/Godot4_手感调参实验室'
SPEC = LAB + '/assets/data/tuning.json'


def run_cli(directory, *args):
    return subprocess.run([sys.executable, '-B', str(directory / TOOL), *args], cwd=directory,
                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)


class RepositoryCheck(unittest.TestCase):
    def test_real_checkout_read_only(self):
        run = run_cli(HERE, '--check')
        self.assertEqual(run.returncode, 0, run.stdout)
        self.assertIn('SSOT_SYNC_PASS', run.stdout)


class SandboxTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(dir=HERE, prefix='.test-sync-')
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.tools = self.root / HERE.relative_to(HERE.parent.parent)
        self.tools.mkdir(parents=True, exist_ok=True)
        for name in (TOOL, MAP):
            shutil.copy(HERE / name, self.tools / name)
        self.mapping = json.loads((HERE / MAP).read_text(encoding='utf-8'))['copies']
        paths = {SPEC, *self.mapping}
        for copies in self.mapping.values():
            paths.update(copies)
        for rel in paths:
            path = self.root / rel
            path.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(HERE.parent.parent / rel, path)
        self.base = self.root / PHYSICS
        self.export = self.root / 'physics_tuned.json'

    def cli(self, *args, code=0):
        run = run_cli(self.tools, *args)
        self.assertEqual(run.returncode, code, run.stdout)
        return run.stdout

    def lab_export(self):
        data = json.loads(self.base.read_bytes())
        spec = json.loads((self.root / SPEC).read_bytes())
        for field, value in spec['defaults'].items():
            group, key = field.split('.')
            data.setdefault(group, {})[key] = value
        data['movement']['walk_speed'] = 8.8
        data['shrimp']['hitstop_frames'] = 0
        return data

    def test_drift_preview_target_repair(self):
        upstream = self.root / SPRITE
        original = upstream.read_bytes()
        changed = original + b'changed in sandbox'
        upstream.write_bytes(changed)
        copies = self.mapping[SPRITE]
        self.assertEqual(len(copies), 5)
        log = self.cli(code=1)
        self.assertEqual(log.count('漂移\t'), 5)
        self.assertIn(hashlib.sha256(changed).hexdigest(), log)
        for dest in copies:
            self.assertIn(dest, log)
        self.cli('--apply', '--dry-run')
        self.assertTrue(all((self.root / d).read_bytes() == original for d in copies))
        self.cli('--apply', '--target', 'lab')
        for dest in copies:
            self.assertEqual((self.root / dest).read_bytes(), changed if dest.startswith(LAB) else original)
        self.assertEqual(self.cli('--check', code=1).count('漂移\t'), 4)
        self.cli('--apply')
        self.assertIn('SSOT_SYNC_PASS', self.cli('--check'))
        stamps = [(self.root / dest).stat().st_mtime_ns for dest in copies]
        self.cli('--apply')
        self.assertEqual(stamps, [(self.root / dest).stat().st_mtime_ns for dest in copies])

    def test_missing_and_atomic_replacement(self):
        dest = self.root / self.mapping[SPRITE][0]
        before = dest.read_bytes()
        with dest.open('rb') as handle:
            (self.root / SPRITE).write_bytes(before + b'1')
            self.cli('--apply')
            self.assertEqual(handle.read(), before)
        dest.unlink()
        self.assertIn('副本缺失', self.cli('--check', code=1))
        self.cli('--apply')
        self.assertEqual(dest.read_bytes(), before + b'1')
        self.assertIn('SSOT_SYNC_PASS', self.cli())

    def test_missing_source_prevents_partial_writes(self):
        src = self.root / SPRITE
        src.unlink()
        dest = self.root / self.mapping[PHYSICS][0]
        dest.write_bytes(b'previous')
        self.assertIn('源缺失', self.cli('--check', code=1))
        self.cli('--apply', code=1)
        self.assertEqual(dest.read_bytes(), b'previous')

    def test_tuned_roundtrip(self):
        original = self.base.read_bytes()
        tuned = self.lab_export()
        self.export.write_text(json.dumps(tuned), encoding='utf-8')
        unrelated = self.root / self.mapping[SPRITE][0]
        unrelated.write_bytes(b'leave unrelated drift in place')
        output = self.cli('--from-tuned', self.export, '--dry-run')
        self.assertIn('movement.walk_speed', output)
        self.assertIn('预计更新 4 个文件', output)
        paths = [self.base, *(self.root / d for d in self.mapping[PHYSICS])]
        self.assertTrue(all(p.read_bytes() == original for p in paths))
        log = self.cli('--from-tuned', self.export)
        for field in ('movement.coyote_s', 'boss.chase_speed', 'boss.accel_curve', 'wind.speed'):
            self.assertIn(field, log)
        expected = json.loads(original)
        expected['movement']['walk_speed'] = 8.8
        expected['shrimp']['hitstop_frames'] = 0
        self.assertEqual(expected, json.loads(self.base.read_bytes()))
        self.assertIs(type(json.loads(self.base.read_bytes())['shrimp']['hitstop_frames']), int)
        self.assertTrue(all(p.read_bytes() == self.base.read_bytes() for p in paths))
        self.assertEqual(unrelated.read_bytes(), b'leave unrelated drift in place')
        self.assertIn('预计更新 0 个文件', self.cli('--from-tuned', self.export, '--dry-run'))

    def test_invalid_exports_preserve_all_four_files(self):
        old = self.base.read_bytes()
        cases = [('units', None, 'pixels'), ('revision', None, 'stale'),
                 ('movement', 'walk_speed', True), ('movement', 'walk_speed', '8.8'),
                 ('movement', 'walk_speed', 100), ('movement', 'gravity', float('nan')),
                 ('movement', 'walk_speed', float('inf')), ('shrimp', 'hitstop_frames', 1.5),
                 ('calibration', 'abyss_drop_tiles', [0]), ('movement', 'typo', 6)]
        inputs = ['[]', '{', '{"movement": {}, "movement": {}}']
        data = self.lab_export()
        del data['movement']['jump_speed']
        inputs.append(json.dumps(data))
        for key, leaf, value in cases:
            data = self.lab_export()
            if leaf:
                data[key][leaf] = value
            else:
                data[key] = value
            inputs.append(json.dumps(data))
        for value in inputs:
            with self.subTest(export=value[:100]):
                self.export.write_text(value, encoding='utf-8')
                self.cli('--from-tuned', self.export, code=1)
                for name in [PHYSICS, *self.mapping[PHYSICS]]:
                    self.assertEqual((self.root / name).read_bytes(), old)
        self.cli('--from-tuned', self.export, '--target', 'lab', code=2)

    def test_unchanged_export_preserves_source_format(self):
        data = json.loads(self.base.read_bytes())
        data['movement']['size_tiles'] = 1
        data['calibration']['abyss_drop_tiles'] = [0.0, 2.0, 4.0]
        self.export.write_text(json.dumps(data), encoding='utf-8')
        stamp = self.base.stat().st_mtime_ns
        self.assertIn('0 处差异', self.cli('--from-tuned', self.export))
        self.assertEqual(self.base.stat().st_mtime_ns, stamp)

    def test_publish_failure_rolls_back_tuned_files(self):
        old = self.base.read_bytes()
        missing = self.root / self.mapping[PHYSICS][0]
        missing.unlink()
        self.export.write_text(json.dumps(self.lab_export()), encoding='utf-8')
        replace = sync.os.replace
        fail_at = self.root / self.mapping[PHYSICS][1]

        def fail_one_rename(src, dst):
            if dst == fail_at:
                raise OSError('模拟替换失败')
            replace(src, dst)

        with patch.object(sync, 'ROOT', self.root):
            pairs = [(Path(PHYSICS), Path(d)) for d in self.mapping[PHYSICS]]
            replacement = sync.tuned_bytes(self.export)
            rows = sync.inspect(pairs, replacement)
            with patch.object(sync.os, 'replace', fail_one_rename), self.assertRaises(OSError):
                sync.install(rows, replacement)
        self.assertFalse(missing.exists())
        self.assertEqual(old, self.base.read_bytes())
        self.assertEqual(old, fail_at.read_bytes())
        self.assertFalse(list(self.root.rglob('.ssot-*')))

    def test_symlink_and_map_boundaries(self):
        dest = self.root / self.mapping[SPRITE][0]
        sentinel = self.root / 'protected.png'
        sentinel.write_bytes(b'protected')
        dest.unlink()
        dest.symlink_to(sentinel)
        self.assertIn('符号链接', self.cli('--apply', code=1))
        self.assertEqual(sentinel.read_bytes(), b'protected')
        dest.unlink()
        for invalid in ('../protected.png', '/protected.png', self.mapping[SPRITE][1]):
            with self.subTest(path=invalid):
                manifest = json.loads((HERE / MAP).read_bytes())
                manifest['copies'][SPRITE][0] = invalid
                (self.tools / MAP).write_text(json.dumps(manifest), encoding='utf-8')
                self.cli('--apply', code=1)
                self.assertFalse(dest.exists())

    def test_ci_priority_drift_and_optional_shader(self):
        for full in (False, True):
            self.assertEqual(ci.discover(self.root)[0], ci.SYNC)
            (self.root / self.mapping[SPRITE][0]).write_bytes(b'drift')
            row = ci.check(self.root, ci.SYNC, sys.executable, None, full, None)
            self.assertEqual((row['status'], row['exit_code']), ('FAIL', 1))
            row = ci.check(self.root, ci.SHADERS, sys.executable, None, full, None)
            self.assertEqual(row['status'], 'SKIP')
        shader = self.root / ci.SHADERS
        shader.parent.mkdir()
        shader.write_text("print('STATIC_SHADERS_PASS')\n", encoding='utf-8')
        self.assertEqual(ci.check(self.root, ci.SHADERS, sys.executable, None, False, None)['status'], 'PASS')
        row = ci.check(self.root, ci.SHADERS, sys.executable, None, True, 'engine')
        self.assertEqual(row['status'], 'FAIL')
        with shader.open('a', encoding='utf-8') as f:
            f.write("import sys\nassert sys.argv[1:] == ['--godot', 'engine']\nprint('GODOT_SHADERS_PASS')\n")
        self.assertEqual(ci.check(self.root, ci.SHADERS, sys.executable, None, True, 'engine')['status'], 'PASS')


if __name__ == '__main__':
    unittest.main(verbosity=2)
