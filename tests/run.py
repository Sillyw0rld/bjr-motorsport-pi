#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (c) 2026 Sillyw0rld
"""Run BJR:ME PI's offline tests from the repository root.

Needs LuaJIT (the game's Lua) on PATH. Runs every tests/test_*.lua and
tests/test_*.py, then checks that every Lua file compiles and every JSON file
parses. Exit code 0 only when everything passes.
"""
import json
import os
import subprocess
import sys
from pathlib import Path

root = Path(__file__).resolve().parents[1]
os.environ['LUA_PATH'] = str(root / 'client/lua/?.lua') + ';' + os.environ.get('LUA_PATH', ';;')
failed = []
for test in sorted((root / 'tests').glob('test_*.lua')):
    print(f'\n{test.name}', flush=True)
    if subprocess.run(['luajit', str(test.relative_to(root))], cwd=root).returncode:
        failed.append(test.name)
for test in sorted((root / 'tests').glob('test_*.py')):
    print(f'\n{test.name}', flush=True)
    if subprocess.run([sys.executable, '-I', str(test)], cwd=root).returncode:
        failed.append(test.name)
lua = [f for f in sorted(root.rglob('*.lua')) if '.git' not in f.parts]
for f in lua:
    if subprocess.run(['luajit', '-e', 'assert(loadfile(' + json.dumps(str(f)) + '))'], cwd=root).returncode:
        failed.append(f'syntax: {f.relative_to(root)}')
data = [f for f in sorted(root.rglob('*.json')) if '.git' not in f.parts]
for f in data:
    try:
        json.loads(f.read_text(encoding='utf-8'))
    except ValueError as e:
        failed.append(f'json: {f.relative_to(root)}: {e}')
print()
if failed:
    print('FAIL: ' + ', '.join(failed))
    sys.exit(1)
print(f'PASS: all tests, {len(lua)} Lua files compile, {len(data)} JSON files parse')
