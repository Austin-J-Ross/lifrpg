"""Tests for scripts/ios-tests. Run with: python3 -m unittest scripts/test_ios_tests.py"""
import json
import os
import shutil
import subprocess
import tempfile
import unittest

SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'ios-tests')

def read(path):
    with open(path) as file:
        return file.read()


FAKE_XCODEBUILD = '''#!/usr/bin/env python3
import os, re, sys
names = [a.split('/')[-1] for a in sys.argv if a.startswith('-only-testing')] or ['testReward', 'testTrait', 'testScreen']
bad = os.environ.get('BAD', '').split()
open(os.environ['LOG'], 'w').write(' '.join(names))
for n in names:
    print("Test Case '-[LifeRPGTests.RulesTests %s]' %s (0.1 seconds)." % (n, 'failed' if n in bad else 'passed'))
sys.exit(65 if set(bad) & set(names) else 0)
'''
RULES = '''import XCTest
final class RulesTests: XCTestCase {
    func testReward() {
        XCTAssertTrue(true)
    }

    func testTrait() {
        help()
    }

    func help() {
        print(1)
    }
}
'''
MAP = {'default': ['LifeRPGTests/*'], 'groups': {'screens': ['testScreen']},
       'files': {'LifeRPG/Rewards.swift': ['testReward'], 'LifeRPG/Traits.swift': ['testTrait', '@screens']}}


class Runner(unittest.TestCase):
    def setUp(self):
        self.root = tempfile.mkdtemp()
        self.addCleanup(shutil.rmtree, self.root)
        self.write('scripts/ios-tests', read(SCRIPT))
        self.write('bin/xcodebuild', FAKE_XCODEBUILD)
        os.chmod(os.path.join(self.root, 'bin/xcodebuild'), 0o755)
        self.write('ios/test-map.json', json.dumps(MAP))
        self.write('ios/LifeRPG/Rewards.swift', 'a\n')
        self.write('ios/LifeRPG/Traits.swift', 'a\n')
        self.write('ios/LifeRPGTests/RulesTests.swift', RULES)
        self.write('ios/LifeRPGUITests/ScreenTests.swift',
                   'final class ScreenTests: XCTestCase {\n    func testScreen() {\n        x()\n    }\n}\n')
        for args in (['init', '-qb', 'main'], ['add', '-A'],
                     ['-c', 'user.name=t', '-c', 'user.email=t@t', 'commit', '-qm', 'x'],
                     ['update-ref', 'refs/remotes/origin/main', 'HEAD']):
            subprocess.run(['git', '-C', self.root] + args, check=True)

    def write(self, path, text):
        full = os.path.join(self.root, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, 'w') as file:
            file.write(text)

    def run_tool(self, *args, bad=''):
        """Exit code, output and the names of the tests that ran."""
        log = os.path.join(self.root, 'log')
        if os.path.exists(log):
            os.remove(log)
        env = dict(os.environ, PATH=os.path.join(self.root, 'bin') + os.pathsep + os.environ['PATH'], LOG=log, BAD=bad)
        env.pop('GITHUB_ACTIONS', None)
        result = subprocess.run(['python3', os.path.join(self.root, 'scripts/ios-tests')] + list(args),
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, env=env)
        ran = read(log).split() if os.path.exists(log) else []
        return result.returncode, result.stdout, ran

    def test_runs_only_what_changed_since_the_last_run(self):
        self.assertEqual(self.run_tool('affected')[2], [])
        self.write('ios/LifeRPG/Rewards.swift', 'b\n')
        self.assertEqual(self.run_tool('affected')[::2], (0, ['testReward']))
        self.assertEqual(self.run_tool('affected')[::2], (0, []))
        self.write('ios/LifeRPG/Traits.swift', 'b\n')
        self.assertEqual(self.run_tool('affected')[2], ['testTrait', 'testScreen'])

    def test_failures_run_again_without_the_tests_that_passed(self):
        self.write('ios/LifeRPG/Traits.swift', 'b\n')
        self.assertEqual(self.run_tool('affected', bad='testTrait')[0], 65)
        self.assertNotEqual(self.run_tool('full', '--feature-done')[0], 0)
        self.assertEqual(self.run_tool('affected')[::2], (0, ['testTrait']))

    def test_full_waits_for_the_affected_tests_and_runs_once(self):
        self.write('ios/LifeRPG/Rewards.swift', 'b\n')
        self.assertEqual(self.run_tool('full', '--feature-done')[::2], (1, []))
        self.run_tool('affected')
        self.assertEqual(self.run_tool('full')[::2], (1, []))
        self.assertEqual(self.run_tool('full', '--feature-done')[::2], (0, ['testReward', 'testTrait', 'testScreen']))
        self.assertEqual(self.run_tool('full', '--feature-done')[::2], (0, []))

    def test_edited_tests_and_helpers(self):
        self.write('ios/LifeRPGTests/RulesTests.swift', RULES.replace('(true)', '(1 == 1)'))
        self.assertEqual(self.run_tool('affected')[2], ['testReward'])
        self.write('ios/LifeRPGTests/RulesTests.swift', RULES.replace('(true)', '(1 == 1)').replace('print(1)', 'print(2)'))
        self.assertEqual(self.run_tool('affected')[2], ['testTrait'])

    def test_unmapped_file_and_test_still_run(self):
        self.write('ios/LifeRPG/New.swift', 'a\n')
        self.assertEqual(self.run_tool('affected')[2], ['testReward', 'testTrait'])
        self.write('ios/LifeRPGTests/RulesTests.swift', RULES.replace('    func help', '    func testNew() {\n    }\n\n    func help'))
        self.assertIn('testNew', self.run_tool('affected')[2])
        self.write('ios/LifeRPG/Rewards.swift', 'c\n')
        self.assertEqual(self.run_tool('affected')[2], ['testNew', 'testReward'])
        self.assertEqual(self.run_tool('check')[0], 1)


class Guard(unittest.TestCase):
    def denied(self, tool, details):
        result = subprocess.run(['python3', SCRIPT, 'guard'], input=json.dumps({'tool_name': tool, 'tool_input': details}),
                                stdout=subprocess.PIPE, text=True, check=True)
        return 'deny' in result.stdout

    def test_whole_suite_is_refused(self):
        for command in ('xcodebuild test', 'cd ios && xcodebuild -scheme LifeRPG \\\n -quiet test | tee log',
                        'xcodebuild -only-testing:LifeRPGUITests test', 'NSUnbuffered=YES xcrun xcodebuild test',
                        'bash -c "xcodebuild test"', 'set -o pipefail\nxcodebuild test-without-building',
                        'xcodebuild -skip-testing:A/B/c test', 'xcodebuild "-only-testing:LifeRPGTests/RulesTests" test'):
            self.assertTrue(self.denied('Bash', {'command': command}), command)
        self.assertTrue(self.denied('mcp__MobileBuildMCP__test_sim', {}))

    def test_everything_else_is_allowed(self):
        for command in ('xcodebuild build', 'xcodebuild -scheme test build', 'ls test', 'git commit -m "xcodebuild test"',
                        'xcodebuild -only-testing:LifeRPGTests/RulesTests/testAssets test', 'xcodebuild build-for-testing',
                        "cat > x <<'EOF'\nxcodebuild test\nEOF\nls", 'scripts/ios-tests affected', "echo it's"):
            self.assertFalse(self.denied('Bash', {'command': command}), command)
        self.assertFalse(self.denied('mcp__MobileBuildMCP__test_sim',
                                     {'extraArgs': ['-only-testing:LifeRPGTests/RulesTests/testAssets']}))


if __name__ == '__main__':
    unittest.main()
