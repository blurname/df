#!/usr/bin/env python3
"""Read-only macOS developer disk audit (safe against FUSE/OrbStack mounts)."""

from collections import defaultdict
from datetime import date, datetime
import json
import os
import pathlib
import subprocess
import sys

HOME = pathlib.Path.home()
GIT_ROOT = pathlib.Path(os.environ.get('DISK_CLEANUP_GIT_ROOT', str(HOME / 'git')))
RECENT_DAYS = int(os.environ.get('DISK_CLEANUP_RECENT_DAYS', '3'))


def run(cmd: list[str]) -> str:
    try:
        return subprocess.check_output(cmd, text=True, stderr=subprocess.DEVNULL).strip()
    except Exception:
        return ''


def du_kb(path: pathlib.Path) -> int:
    if not path.exists():
        return 0
    out = run(['du', '-skx', str(path)])
    if not out:
        return 0
    try:
        return int(out.split()[0])
    except ValueError:
        return 0


def fmt_kb(kb: int) -> str:
    mb = kb / 1024
    if mb >= 1024:
        return f'{mb / 1024:.2f}G'
    return f'{mb:.1f}M'


def print_disk_overview() -> None:
    print('=== DISK OVERVIEW ===')
    print(run(['df', '-h', '/']))
    snaps = run(['tmutil', 'listlocalsnapshots', '/'])
    if snaps:
        lines = [line for line in snaps.splitlines() if line.strip()]
        if len(lines) > 1:
            print('APFS local snapshots:')
            for line in lines:
                print(' ', line)


def parse_docker_size_mb(size_str: str) -> float:
    s = size_str.strip().upper()
    for suf, mult in (('TB', 1024 * 1024), ('GB', 1024), ('MB', 1), ('KB', 1 / 1024), ('B', 1 / (1024 * 1024))):
        if s.endswith(suf):
            try:
                return float(s[:-len(suf)]) * mult
            except ValueError:
                return 0.0
    return 0.0


def print_docker() -> None:
    out = run(['docker', 'system', 'df'])
    if not out:
        return
    print('\n=== DOCKER / ORBSTACK ===')
    print(out)

    dfv = run(['docker', 'system', 'df', '-v'])
    if not dfv:
        return

    in_vol = False
    vols: list[tuple[float, str, str, str]] = []
    for line in dfv.splitlines():
        if line.startswith('Local Volumes space usage:'):
            in_vol = True
            continue
        if in_vol:
            if line.startswith('Build cache usage:') or not line.strip():
                if vols:
                    break
                continue
            if line.startswith('VOLUME NAME'):
                continue
            parts = line.split()
            if len(parts) >= 3:
                vname, links, size_str = parts[0], parts[1], parts[2]
                vols.append((parse_docker_size_mb(size_str), vname, links, size_str))

    if not vols:
        return

    vol_to_containers: dict[str, list[tuple[str, str]]] = defaultdict(list)
    c_ids = run(['docker', 'ps', '-aq']).split()
    if c_ids:
        insp_raw = run(['docker', 'inspect', *c_ids])
        if insp_raw:
            try:
                for c in json.loads(insp_raw):
                    cname = c.get('Name', '').lstrip('/')
                    state = c.get('State', {}).get('Status', '')
                    for m in c.get('Mounts', []):
                        if m.get('Type') == 'volume':
                            vol_to_containers[m.get('Name', '')].append((cname, state))
            except json.JSONDecodeError:
                pass

    go_cache_vols = [v for v in vols if 'go-build-cache' in v[1] and v[0] >= 50]
    go_cache_vols.sort(reverse=True)
    if go_cache_vols:
        total_kb = int(sum(v[0] for v in go_cache_vols) * 1024)
        print(f'\n=== DOCKER GO-BUILD-CACHE VOLUMES (TIER 1, total {fmt_kb(total_kb)}) ===')
        for _, vname, _, size_str in go_cache_vols:
            owners = ', '.join(f'{c}({st})' for c, st in vol_to_containers.get(vname, [])) or '<UNMOUNTED>'
            print(f'  {size_str:>8} | {vname:40} | {owners}')

    large_other_vols = [v for v in vols if 'go-build-cache' not in v[1] and v[0] >= 500]
    large_other_vols.sort(reverse=True)
    if large_other_vols:
        print('\n=== DOCKER OTHER LARGE VOLUMES (>= 500M, TIER 3 REPORT ONLY) ===')
        for _, vname, _, size_str in large_other_vols[:10]:
            owners = ', '.join(f'{c}({st})' for c, st in vol_to_containers.get(vname, [])) or '<UNMOUNTED>'
            print(f'  {size_str:>8} | {vname:40} | {owners}')


def print_tier1_caches() -> None:
    targets = [
        ('Go build cache', HOME / 'Library/Caches/go-build'),
        ('npm cache', HOME / '.npm'),
        ('pnpm store', HOME / 'Library/pnpm/store'),
        ('pnpm cache', HOME / 'Library/Caches/pnpm'),
        ('Homebrew cache', HOME / 'Library/Caches/Homebrew'),
        ('VSCode ShipIt', HOME / 'Library/Caches/com.microsoft.VSCode.ShipIt'),
        ('Playwright cache', HOME / 'Library/Caches/ms-playwright'),
        ('uv cache', HOME / '.cache/uv'),
        ('pip cache', HOME / 'Library/Caches/pip'),
        ('zig cache', HOME / '.cache/zig'),
        ('gradle cache', HOME / '.gradle'),
        ('cluby-game-assets', HOME / '.cache/cluby-game-assets'),
    ]
    rows = []
    for label, path in targets:
        kb = du_kb(path)
        if kb >= 50 * 1024:
            rows.append((kb, label, str(path)))
    rows.sort(reverse=True)
    print(f'\n=== TIER 1 & CACHE DIRS (>= 50M, total {fmt_kb(sum(r[0] for r in rows))}) ===')
    for kb, label, path in rows:
        print(f'  {fmt_kb(kb):>7} | {label:20} | {path}')


def print_worktrees_and_clones() -> None:
    if not GIT_ROOT.is_dir():
        return
    today = date.today()
    recent_wt, clean_old_wt, dirty_old_wt = [], [], []
    clones_by_remote: dict[str, list[tuple[str, str, str]]] = defaultdict(list)

    for entry in sorted(GIT_ROOT.iterdir()):
        if not entry.is_dir():
            continue
        dotgit = entry / '.git'
        if dotgit.is_file():
            kb = du_kb(entry)
            dirty_out = run(['git', '-C', str(entry), 'status', '--porcelain'])
            dirty_n = len(dirty_out.splitlines()) if dirty_out else 0
            branch = run(['git', '-C', str(entry), 'branch', '--show-current']) or '(detached)'
            dt_str = run(['git', '-C', str(entry), 'log', '-1', '--format=%cs'])
            age_days = 999
            if dt_str:
                try:
                    age_days = (today - datetime.strptime(dt_str, '%Y-%m-%d').date()).days
                except ValueError:
                    pass
            item = (kb, str(entry), branch, dirty_n, dt_str or 'unknown')
            if age_days <= RECENT_DAYS:
                recent_wt.append(item)
            elif dirty_n == 0:
                clean_old_wt.append(item)
            else:
                dirty_old_wt.append(item)
        elif dotgit.is_dir():
            remote = run(['git', '-C', str(entry), 'remote', 'get-url', 'origin'])
            repo_name = remote.rstrip('/').split('/')[-1] if remote else '(no-remote)'
            dt_str = run(['git', '-C', str(entry), 'log', '-1', '--format=%cs']) or 'unknown'
            branch = run(['git', '-C', str(entry), 'branch', '--show-current']) or '(detached)'
            clones_by_remote[repo_name].append((entry.name, dt_str, branch))

    for title, bucket in (
        (f'ACTIVE WORKTREES (<= {RECENT_DAYS}d, KEEP)', recent_wt),
        ('CLEAN OLD WORKTREES (dirty=0, SAFE TO REMOVE)', clean_old_wt),
        ('DIRTY OLD WORKTREES (dirty>0, CONFIRM BEFORE FORCE REMOVE)', dirty_old_wt),
    ):
        bucket.sort(reverse=True)
        total = fmt_kb(sum(x[0] for x in bucket))
        print(f'\n=== {title}: {len(bucket)} dirs, {total} ===')
        for kb, path, br, dirty_n, dt_str in bucket:
            print(f'  {fmt_kb(kb):>7} | dirty={dirty_n:<3} | {dt_str} | {br} | {path}')

    dup_remotes = {k: v for k, v in clones_by_remote.items() if len(v) > 1}
    if dup_remotes:
        print('\n=== DUPLICATE FULL CLONES IN ~/git ===')
        for remote, entries in sorted(dup_remotes.items()):
            names = ', '.join(f'{name}({dt})' for name, dt, _ in entries)
            print(f'  {remote} ({len(entries)} copies): {names}')


def main() -> int:
    print_disk_overview()
    print_docker()
    print_tier1_caches()
    print_worktrees_and_clones()
    return 0


if __name__ == '__main__':
    sys.exit(main())
