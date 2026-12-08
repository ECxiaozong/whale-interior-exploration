#!/usr/bin/env python3
"""黑盒回归：真实仓库只读，写入用例仅操作本目录下的临时副本。"""
from argparse import Namespace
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
SPRITE = '02_权威美术与音频资产/美术精灵动画帧包/hippo_base_sheet.png'
FROZEN_COPY = sync.FROZEN / 'Godot4_鲸魂曲原型工程/assets/sprites/hippo_base_sheet.png'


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
        self.mapping = {SPRITE: self.mapping[SPRITE]}
        (self.tools / MAP).write_text(json.dumps({'version': 1, 'copies': self.mapping}), encoding='utf-8')
        self.godot, self.website = [self.root / dest for dest in self.mapping[SPRITE]]
        for path in (self.root / SPRITE, self.godot, self.website, self.root / FROZEN_COPY):
            path.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(HERE.parent.parent / SPRITE, path)
        self.catalogue = self.root / sync.CATALOGUE
        self.key = self.godot.relative_to(self.root / sync.GODOT).as_posix()
        self.catalogue.write_text(json.dumps({self.key: hashlib.sha256(self.godot.read_bytes()).hexdigest()},
                                             ensure_ascii=False), encoding='utf-8')

    def cli(self, *args, code=0):
        run = run_cli(self.tools, *args)
        self.assertEqual(run.returncode, code, run.stdout)
        return run.stdout

    def test_drift_preview_target_repair(self):
        upstream = self.root / SPRITE
        original = upstream.read_bytes()
        changed = original + b'changed in sandbox'
        upstream.write_bytes(changed)
        copies = self.mapping[SPRITE]
        log = self.cli(code=1)
        self.assertEqual(log.count('漂移\t'), 3)
        self.assertIn(hashlib.sha256(changed).hexdigest(), log)
        for dest in copies:
            self.assertIn(dest, log)
        self.cli('--apply', '--dry-run')
        self.assertTrue(all((self.root / d).read_bytes() == original for d in copies))
        self.cli('--apply', '--target', 'godot')
        self.assertEqual(self.godot.read_bytes(), changed)
        self.assertEqual(self.website.read_bytes(), original)
        self.assertEqual((self.root / FROZEN_COPY).read_bytes(), original)
        self.assertEqual(json.loads(self.catalogue.read_bytes())[self.key], hashlib.sha256(changed).hexdigest())
        self.assertEqual(self.cli('--check', code=1).count('漂移\t'), 1)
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
        self.godot.write_bytes(b'previous')
        self.assertIn('源缺失', self.cli('--apply', code=1))
        self.assertEqual(self.godot.read_bytes(), b'previous')

    def test_publish_failure_rolls_back_targets_and_catalogue(self):
        upstream = self.root / SPRITE
        old = upstream.read_bytes()
        old_catalogue = self.catalogue.read_bytes()
        self.godot.unlink()
        upstream.write_bytes(old + b'changed in sandbox')
        replace = sync.os.replace

        def fail_one_rename(src, dst):
            if dst == self.catalogue:
                raise OSError('模拟替换失败')
            replace(src, dst)

        with patch.object(sync, 'ROOT', self.root):
            pairs = [(Path(SPRITE), Path(dest)) for dest in self.mapping[SPRITE]]
            rows = sync.inspect(pairs)
            with patch.object(sync.os, 'replace', fail_one_rename), self.assertRaises(OSError):
                sync.install(rows)
        self.assertFalse(self.godot.exists())
        self.assertEqual(self.website.read_bytes(), old)
        self.assertEqual(self.catalogue.read_bytes(), old_catalogue)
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
        for invalid in ('../protected.png', '/protected.png', self.mapping[SPRITE][1], FROZEN_COPY.as_posix()):
            with self.subTest(path=invalid):
                manifest = {'version': 1, 'copies': {SPRITE: self.mapping[SPRITE].copy()}}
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


    def test_preview_and_room_design_invocation(self):
        preview = self.root / ci.TILED_PREVIEW
        preview.parent.mkdir(parents=True)
        preview.write_text("import sys\nassert sys.argv[1:] == ['--godot', 'engine']\n")
        self.assertEqual(ci.check(self.root, ci.TILED_PREVIEW, sys.executable, None, False, None)['status'],
                         'SKIP')
        self.assertEqual(ci.check(self.root, ci.TILED_PREVIEW, sys.executable, None, False, 'engine')['status'],
                         'PASS')
        default, _ = ci.invocation(ci.ROOM_DESIGN, sys.executable, False, None)
        strict, _ = ci.invocation(ci.ROOM_DESIGN, sys.executable, False, None, strict=True)
        self.assertEqual(strict, default + ['--strict'])

    def test_historical_failures_are_reported_without_blocking(self):
        def row(validator, status):
            return dict(module=validator.split('/')[0], validator=validator, scope='测试',
                        status=status, elapsed_ms=0, summary='', output='')
        checks = [row(ci.SYNC, 'PASS'), row(ci.GOLD, 'FAIL'),
                  row(ci.A11Y, 'FAIL'), row(ci.LAUNCH, 'FAIL')]
        args = Namespace(full=False, with_godot=None, json_out=None)
        with patch.object(ci, 'HERE', self.tools):
            self.assertEqual(ci.publish(checks, args, 0, sys.executable), 0)
            report = json.loads((self.tools / 'ci_report.json').read_bytes())
            self.assertEqual(report['check_counts']['FAIL'], 0)
            self.assertEqual(report['historical_counts']['FAIL'], 3)
            checks.append(row(ci.TILED, 'FAIL'))
            self.assertEqual(ci.publish(checks, args, 0, sys.executable), 1)


if __name__ == '__main__':
    unittest.main(verbosity=2)
