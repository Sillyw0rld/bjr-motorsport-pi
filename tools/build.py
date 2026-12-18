#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
# Copyright (c) 2026 Sillyw0rld
"""Build BJR:ME PI's two packages into dist/ (or --out).

  bjrmePi.zip         the mod: BeamNG.drive mods folder (single player), or a
                      BeamMP server's Resources/Client folder
  bjrmePi-server.zip  BeamMP server plugin: unzip into Resources/Server
                      (creates Resources/Server/BJRMEPI)

The archives are reproducible: sorted entries and fixed timestamps.
"""
import argparse
import hashlib
import sys
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
STAMP = (2026, 1, 1, 0, 0, 0)


def files(base):
    return sorted(p for p in base.rglob('*') if p.is_file() and '__pycache__' not in p.parts)


def write(zip_path, entries):
    with zipfile.ZipFile(zip_path, 'w', zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for name, path in entries:
            info = zipfile.ZipInfo(name, STAMP)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = 0o644 << 16
            z.writestr(info, path.read_bytes())
    return hashlib.sha256(zip_path.read_bytes()).hexdigest()


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    ap.add_argument('--out', type=Path, default=ROOT / 'dist')
    a = ap.parse_args()
    a.out.mkdir(parents=True, exist_ok=True)
    client = ROOT / 'client'
    server = ROOT / 'server'
    extra = [(n, ROOT / n) for n in ('LICENSE', 'LICENSING.md', 'NOTICE', 'README.md') if (ROOT / n).is_file()]
    c = [(p.relative_to(client).as_posix(), p) for p in files(client)] + extra
    s = [(p.relative_to(server).as_posix(), p) for p in files(server) if p.name != 'ratings.json']
    s += [('BJRMEPI/' + n, p) for n, p in extra]
    if not any(n == 'scripts/bjrmePi/modScript.lua' for n, _ in c):
        sys.exit('client/scripts/bjrmePi/modScript.lua missing')
    if not any(n == 'BJRMEPI/main.lua' for n, _ in s):
        sys.exit('server/BJRMEPI/main.lua missing')
    for name, entries in (('bjrmePi.zip', c), ('bjrmePi-server.zip', s)):
        digest = write(a.out / name, entries)
        print(f'{a.out / name}: {len(entries)} files, sha256 {digest}')


if __name__ == '__main__':
    main()
