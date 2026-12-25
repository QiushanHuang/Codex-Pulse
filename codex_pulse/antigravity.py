"""Optional read-only quota reporting through the documented Antigravity CLI."""
from datetime import datetime
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time
from .core import burn_rate


class UsageUnavailable(Exception):
    pass


class RecentQuotaSamples:
    """Track actual samples during the current monitor run, independently per quota window."""
    def __init__(self):
        self.points = {}

    def clear(self):
        self.points.clear()

    def observe(self, groups, at):
        reported = {}
        result = []
        for group in groups:
            windows = []
            for window in group['windows']:
                key = (group['id'], window['id'])
                point = {'at': at, 'used': 100-window['remaining'], 'reset': window['reset']}
                points = self.points.get(key, [])
                if points:
                    last = points[-1]
                    a, b = last['reset'], point['reset']
                    same_window = (abs(a-b) <= 60 if a is not None and b is not None else
                                   a is None and b is None and last['used'] == point['used'])
                    if not same_window or point['used'] < last['used'] or not 0 < at-last['at'] <= 600:
                        points = []
                reported[key] = points = [p for p in points if at-p['at'] <= 3600][-179:] + [point]
                windows.append({
                    **window,
                    'burnRate': burn_rate(points) if point['reset'] is not None else None,
                    'history': [{'at': p['at'], 'remaining': round(100-p['used'], 4)} for p in points],
                })
            result.append({**group, 'windows': windows})
        self.points = reported
        return result


def supports_usage(version):
    match = re.fullmatch(r'(?:agy(?: version)?\s+)?v?(\d+)\.(\d+)\.(\d+)', version.strip())
    return match is not None and tuple(map(int, match.groups())) >= (1, 1, 11)


def _list(value):
    return value if isinstance(value, list) else []


def _reset_time(value):
    if not isinstance(value, str):
        return None
    try:
        date = datetime.fromisoformat(value.replace('Z', '+00:00'))
        timestamp = date.timestamp() if date.tzinfo else 0
        return timestamp if timestamp > 0 else None
    except (ValueError, OverflowError, OSError):
        return None


def parse_usage(report):
    if not isinstance(report, dict) or report.get('status') != 'SUCCESS':
        return []
    command = report.get('command')
    if not isinstance(command, dict) or command.get('name') != 'usage':
        return []
    data = command.get('data')
    if not isinstance(data, dict):
        return []
    result = {}
    for group in _list(data.get('groups')):
        if not isinstance(group, dict) or not isinstance(group.get('name'), str):
            continue
        sources = [bucket for bucket in _list(group.get('buckets')) if isinstance(bucket, dict)]
        bucket_ids = [bucket['id'] for bucket in sources if isinstance(bucket.get('id'), str) and bucket['id']]
        name = group['name']
        if set(bucket_ids) & {'gemini-weekly', 'gemini-5h'} or name.casefold() == 'gemini models':
            identifier = 'gemini'
        elif set(bucket_ids) & {'3p-weekly', '3p-5h'} or name.casefold() == 'claude and gpt models':
            identifier = 'claude-gpt'
        else:
            identifier = bucket_ids[0] if bucket_ids else name
        windows = {}
        for bucket in sources:
            window, fraction = bucket.get('window'), bucket.get('remaining_fraction')
            if (window not in ('weekly', '5h') or bucket.get('disabled') is True
                    or type(fraction) not in (int, float) or not 0 <= fraction <= 1):
                continue
            windows.setdefault(window, {'id': window, 'remaining': round(100 * fraction, 4),
                                        'reset': _reset_time(bucket.get('reset_time'))})
        if windows and identifier and identifier not in result:
            ordered = [windows[window] for window in ('weekly', '5h') if window in windows]
            result[identifier] = {'id': identifier, 'name': name, 'windows': ordered}
    return list(result.values())


def _command(binary, args, stop, directory, environment, timeout):
    with tempfile.TemporaryFile() as output, subprocess.Popen(
        [binary, *args], cwd=directory, env=environment, stdin=subprocess.DEVNULL,
        stdout=output, stderr=subprocess.DEVNULL, start_new_session=True,
    ) as child:
        deadline = time.monotonic() + timeout
        while child.poll() is None:
            if stop.wait(0.2) or time.monotonic() >= deadline or os.fstat(output.fileno()).st_size > 1_048_576:
                try:
                    os.killpg(child.pid, 9)
                except ProcessLookupError:
                    pass
                raise UsageUnavailable('Antigravity CLI 未返回额度，请检查 CLI 登录状态。')
        if child.returncode != 0 or os.fstat(output.fileno()).st_size > 1_048_576:
            raise UsageUnavailable('Antigravity CLI 未返回额度，请在终端运行 agy 检查登录。')
        output.seek(0)
        return output.read().decode()


class UsageReader:
    def __init__(self, executable=None):
        self.executable = executable
        self.versioned_binary = None

    def read(self, stop):
        path = os.pathsep.join((str(Path.home() / '.local/bin'), '/opt/homebrew/bin', '/usr/local/bin',
                               os.environ.get('PATH', '/usr/bin:/bin')))
        binary = shutil.which(self.executable or 'agy', path=path)
        if not binary:
            raise UsageUnavailable('需要 Antigravity CLI（agy）。安装并登录后即可同步。')
        stat = os.stat(binary)
        signature = (binary, stat.st_dev, stat.st_ino, stat.st_mtime_ns, stat.st_size)
        with tempfile.TemporaryDirectory(prefix='pulse-antigravity-') as directory:
            # Read-only sampling should stay headless when an account needs to sign in.
            launcher = Path(directory) / 'open'
            launcher.write_text('#!/bin/sh\nexit 1\n')
            launcher.chmod(0o700)
            environment = {**os.environ, 'PATH': directory + os.pathsep + path, 'BROWSER': str(launcher),
                           'AGY_CLI_DISABLE_AUTO_UPDATE': 'true', 'NO_COLOR': '1'}
            if self.versioned_binary != signature:
                version = _command(binary, ['--version'], stop, directory, environment, timeout=8)
                if not supports_usage(version):
                    raise UsageUnavailable('请更新 Antigravity CLI 至支持 /usage JSON 的版本（1.1.11+）。')
                self.versioned_binary = signature
            output = _command(binary, ['-p', '/usage', '--output-format', 'json'],
                              stop, directory, environment, timeout=25)
        groups = parse_usage(json.loads(output))
        if not groups:
            raise UsageUnavailable('Antigravity 未提供额度，请检查 CLI 登录和套餐状态。')
        return groups
