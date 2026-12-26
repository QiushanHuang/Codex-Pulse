"""Sampling daemon and local history. Run with python3 -m codex_pulse.monitor."""
import argparse
import copy
import hashlib
import json
import os
from pathlib import Path
import queue
import shutil
import signal
import sqlite3
import subprocess
import threading
import time

from .codex import AppServer, LocalTasks
from .core import normalize, normalize_credits, normalize_reset_vouchers, normalize_account_usage, normalize_quota_account, apply_account_usage, change_kind, burn_rate
from .core import token_integer
from .monitor_lock import acquire_monitor_lock, MonitorAlreadyRunning, MonitorParentExited
from .attention import overlay
from .file_wake import FileWake
from . import usage_history
from .antigravity import RecentQuotaSamples, UsageReader, UsageUnavailable
from .remote_notifications import RemoteNotifications, read_json, status as remote_status


def quota_interval(tasks):
    return 15 if any(t.get('status') == 'active' or t.get('isRunning') for t in tasks) else 120

def quota_sync_error(first_failure, now, grace_seconds, has_data):
    if not has_data or now - first_failure >= grace_seconds:
        return '暂时无法同步额度，请检查网络或 Codex 登录状态'
    return None


def merge_quota_push(previous, update):
    merged = copy.deepcopy(previous)
    buckets = merged.setdefault('rateLimitsByLimitId', {})
    updates = dict(update.get('rateLimitsByLimitId') or {})
    legacy = update.get('rateLimits')
    if isinstance(legacy, dict):
        updates.setdefault(legacy.get('limitId') or 'codex', legacy)
    for key, bucket in updates.items():
        if isinstance(bucket, dict):
            buckets[key] = {**buckets.get(key, {}), **bucket}
    if legacy is not None:
        merged['rateLimits'] = legacy
    if 'rateLimitResetCredits' in update:
        merged['rateLimitResetCredits'] = update['rateLimitResetCredits']
    return merged


def task_events(previous, tasks, now):
    startup = previous is None
    previous = previous or {}
    events = []
    for task in tasks:
        old = previous.get(task['id'])
        identity = (task['status'], task.get('turnId'), task.get('attentionId'))
        prior = (old['status'], old.get('turnId'), old.get('attentionId')) if old else None
        waiting = task['status'] in ('waiting_approval', 'waiting_input')
        if startup and not waiting:
            continue
        if identity != prior and task['status'] in {'completed', 'failed', 'interrupted', 'waiting_approval', 'waiting_input'} and 0 <= now-task['at'] < (86400 if waiting else 120):
            key = hashlib.sha256(repr((task['id'], identity, task['at'])).encode()).hexdigest()
            events.append({'id': key, 'kind': task['status'], 'at': now if waiting else task['at'], 'message': task['title'],
                           'taskId': task['id'], 'turnId': task.get('turnId')})
    return events


class History:
    def __init__(self, path):
        self.db = sqlite3.connect(path)
        self.db.execute('CREATE TABLE IF NOT EXISTS samples (account TEXT, window TEXT, at REAL, used REAL, reset REAL, data TEXT)')
        self.db.execute('CREATE INDEX IF NOT EXISTS lookup ON samples(account, window, at)')
        usage_history.initialize(self.db)
        self.db.execute('PRAGMA journal_mode=WAL')
        self._committed_tasks = {}
        self._data_version = None

    def observe_tasks(self, tasks, observations, at):
        """Skip only verified, unchanged metadata. Every JSONL sample keeps its own time."""
        version = self.db.execute('PRAGMA data_version').fetchone()[0]
        previous = self._committed_tasks if self._data_version == version else {}
        sampled = {s.get('taskId') for s in observations}
        current, changed = {}, []
        for task in tasks:
            tid, total = task.get('id'), task.get('tokensUsed')
            if not isinstance(tid, str):
                continue
            key = (task.get('title'), total if token_integer(total) else None)
            current[tid] = key
            if tid in sampled or previous.get(tid) != key:
                changed.append(task)
        if changed or observations:
            unsettled = usage_history.observe_tasks(self.db, changed, observations, at)
            for tid in unsettled:
                current.pop(tid, None)
        self._committed_tasks, self._data_version = current, version

    def observe(self, raw, now, record_credit=True):
        account = hashlib.sha256(str(raw.get('accountId') or 'unknown').encode()).hexdigest()
        windows, events = normalize(raw), []
        for window in windows:
            row = self.db.execute('SELECT data FROM samples WHERE account=? AND window=? ORDER BY at DESC LIMIT 1',
                                  (account, window['id'])).fetchone()
            if row:
                old = json.loads(row[0])
                kind = change_kind(old, window, now)
                if kind:
                    events.append({'kind': kind, 'at': now, 'message': f"{window['name']} {window['label']} " +
                                   ('额度已重置' if kind == 'reset' else '额度回升（重置或服务端调整）')})
            self.db.execute('INSERT INTO samples VALUES(?,?,?,?,?,?)',
                            (account, window['id'], now, window['used'], window['reset'], json.dumps(window)))
            points = [{'at': a, 'used': u, 'reset': r} for a, u, r in self.db.execute(
                'SELECT at,used,reset FROM samples WHERE account=? AND window=? AND at>=? ORDER BY at',
                (account, window['id'], now-3600))]
            rate = burn_rate(points)
            window['burnRate'] = rate
            window['hoursLeft'] = round(window['remaining']/rate, 1) if rate and rate > 0 else None
            window['history'] = [{'at': p['at'], 'remaining': 100-p['used']} for p in points]
        if record_credit:
            usage_history.observe_credit(self.db, account, normalize_credits(raw), now)
        self.db.commit()
        return {'windows': windows, 'newEvents': events, 'accountKey': account,
                'credits': normalize_credits(raw),
                'resetVouchers': normalize_reset_vouchers(raw),
                'resetCredits': (raw.get('rateLimitResetCredits') or {}).get('availableCount')}

    def close(self):
        self.db.close()


def atomic(path, value):
    temporary = path.with_name(path.name + f'.{os.getpid()}.tmp')
    temporary.write_text(json.dumps(value, ensure_ascii=False, allow_nan=False))
    temporary.chmod(0o600)
    temporary.replace(path)


class SnapshotPublisher:
    """Publish state changes immediately and keep the existing idle heartbeat."""
    def __init__(self, path, heartbeat=15):
        self.path, self.heartbeat = path, heartbeat
        self._state = self._at = self._signature = None

    def remaining(self, now):
        if self._at is None or now < self._at:
            return 0
        return max(0, self.heartbeat - (now - self._at))

    def publish(self, snapshot):
        # The monitor replaces nested payloads except for the event list,
        # which is extended in place. Keep its membership independent.
        state = snapshot.copy()
        now = state.pop('generatedAt')
        state['events'] = tuple(state['events'])
        if (self.remaining(now) and state == self._state and self._signature is not None
                and FileWake.signature(self.path) == self._signature):
            return False
        atomic(self.path, snapshot)
        self._state, self._at = state, now
        self._signature = FileWake.signature(self.path)
        return True


def load(path, default):
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return default


def antigravity_enabled(settings):
    return isinstance(settings, dict) and settings.get('antigravityEnabled') is True


def sample_antigravity(reader, config_path, stop, refresh, inbox, wake):
    """Sleep until enabled, explicitly refreshed, or the next two-minute sample."""
    recent = RecentQuotaSamples()
    delay = None
    while not stop.is_set():
        refresh.wait(delay)
        refresh.clear()
        if stop.is_set():
            return
        # Recheck opt-in at the point of use, even after a timer or manual refresh.
        if not antigravity_enabled(read_json(config_path).get('windowSettings')):
            recent.clear()
            # A temporarily unreadable config may disagree with the main
            # loop. Let it rearm on its next verified enabled observation.
            inbox.put(('antigravity_off', None, time.time()))
            delay = None
            continue
        try:
            groups, error = reader.read(stop), None
        except UsageUnavailable as issue:
            groups, error = [], str(issue)
        except (OSError, ValueError):
            groups, error = [], 'Antigravity 额度格式暂不可用。'
        at = time.time()
        inbox.put(('antigravity', {'at': at, 'groups': recent.observe(groups, at), 'error': error}, at))
        wake.set()
        delay = 120


def run(args):
    os.umask(0o077)
    directory = Path(args.data_dir).expanduser().resolve()
    directory.mkdir(parents=True, exist_ok=True, mode=0o700)
    directory.chmod(0o700)
    try:
        lock = acquire_monitor_lock(directory / 'monitor.lock', parent=args.parent)
    except MonitorParentExited:
        return
    except MonitorAlreadyRunning as error:
        print(str(error), flush=True)
        raise SystemExit(75)
    config_path = directory / 'config.json'
    if not config_path.exists():
        atomic(config_path, {'lighting': False})
    stop, inbox, wake = threading.Event(), queue.Queue(), threading.Event()
    refresh_quota = threading.Event()
    def stopped(*_):
        stop.set()
        wake.set()
    for sig in (signal.SIGTERM, signal.SIGINT, signal.SIGHUP):
        signal.signal(sig, stopped)
    server = AppServer(args.codex)
    def notification(value):
        if value['method'] == 'account/rateLimits/updated':
            inbox.put(('quota_push', value['params'], time.time()))
        else:
            inbox.put(('account_changed', None, time.time()))
            refresh_quota.set()
        wake.set()
    server.on_notification = notification
    history = History(directory / 'history.sqlite')
    try:
        remote = RemoteNotifications(directory)
        remote.start_worker(stop)
    except Exception:
        remote = None
        remote_status(directory, 'failed', '通知队列暂不可用，额度监控继续运行。', time.time())
    task_reader = LocalTasks()
    snapshot = {'version': 1, 'generatedAt': time.time(), 'quotaAt': 0, 'windows': [], 'tasks': [],
                'events': [], 'quotaError': '正在读取额度', 'taskError': None, 'resetCredits': None, 'credits': None,
                'usage': None, 'usageAt': 0, 'usageError': '正在读取每日用量',
                'taskScope': '本机最近 30 个会话 · 完成表示轮次结束', 'keyboard': {'status': 'off', 'message': '灯光关闭'}}
    old_snapshot = load(directory / 'snapshot.json', {})
    # Keep last known values visibly stale while reconnecting; do not manufacture an empty/full quota.
    for key in ('windows', 'quotaAt', 'resetCredits', 'resetVouchers', 'credits', 'events', 'accountKey', 'usage', 'usageAt'):
        if key in old_snapshot:
            snapshot[key] = old_snapshot[key]

    def sample_quota():
        usage_account, next_usage = None, 0
        failures = 0
        while not stop.is_set():
            refresh_quota.clear()
            try:
                if server.process is None or server.process.poll() is not None:
                    server.start()
                account = server.call('account/read', {'refreshToken': False}).get('account') or {}
                raw = server.call('account/rateLimits/read')
                raw['accountId'] = raw.get('accountId') or account.get('email') or f'unidentified-{os.getpid()}'
                raw['quotaAccount'] = normalize_quota_account(account)
                inbox.put(('quota', raw, time.time()))
                wake.set()
                failures = 0
                account_key = hashlib.sha256(str(raw['accountId']).encode()).hexdigest()
                if usage_account != account_key or time.monotonic() >= next_usage:
                    # Optional analytics failure must not fail a successful quota read.
                    observation = {'accountKey': account_key}
                    try:
                        observation['usage'] = normalize_account_usage(server.call('account/usage/read'))
                    except Exception as error:
                        observation['error'] = f'每日用量暂不可用 · {type(error).__name__}'
                    inbox.put(('usage', observation, time.time()))
                    usage_account, next_usage = account_key, time.monotonic() + 300
                    wake.set()
            except Exception as error:
                inbox.put(('error', f'额度暂不可用 · {type(error).__name__}', time.time()))
                server.close()
                failures += 1
                wake.set()
            if args.once:
                return
            # Account analytics stay at five minutes, including activity-triggered quota reads.
            delay = min(300, 60 * 2**min(failures-1, 3)) if failures else quota_interval(snapshot['tasks'])
            refresh_quota.wait(delay)

    sampler = threading.Thread(target=sample_quota, daemon=True)
    sampler.start()
    refresh_antigravity = threading.Event()
    antigravity_active = False
    antigravity_sampler = None
    if not args.once:
        reader = UsageReader(getattr(args, 'antigravity_cli', None))
        antigravity_sampler = threading.Thread(target=sample_antigravity, daemon=True,
            args=(reader, config_path, stop, refresh_antigravity, inbox, wake))
        antigravity_sampler.start()
    keyboard = None
    if not args.once:
        node = args.node or shutil.which('node')
        if node:
            keyboard = subprocess.Popen([node, str(Path(__file__).resolve().parent.parent / 'scripts' / 'keyboard.mjs'),
                                         'run', str(directory)], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    previous_tasks = None
    watcher = FileWake(wake)
    publisher = SnapshotPublisher(directory / 'snapshot.json', heartbeat=15 if watcher.queue else 5)
    next_quota_trigger = 0
    last_quota = None
    first_quota_failure = None
    refresh_requested = time.time()
    quota_seen = False
    deadline = time.monotonic()+65
    try:
        while not stop.is_set():
            wake.clear()
            approval_deadlines = []
            if args.parent and os.getppid() != args.parent:
                break
            request = load(directory / 'quota-refresh-request.json', {})
            requested_at = request.get('at', 0) if isinstance(request, dict) else 0
            manual_refresh = isinstance(requested_at, (int, float)) and requested_at > refresh_requested
            if manual_refresh:
                refresh_requested = requested_at
                refresh_quota.set()
            try:
                tasks = overlay(directory, task_reader.read(), time.time(), approval_deadlines)
                events = task_events(previous_tasks, tasks, time.time())
                snapshot['events'].extend(events)
                activity_changed = previous_tasks is not None and any(
                    t['id'] not in previous_tasks or
                    (t['status'], t.get('turnId')) != (previous_tasks[t['id']]['status'], previous_tasks[t['id']].get('turnId'))
                    for t in tasks)
                if activity_changed and time.monotonic() >= next_quota_trigger:
                    refresh_quota.set()
                    next_quota_trigger = time.monotonic() + 5
                previous_tasks = {t['id']: t for t in tasks}
                try:
                    history.observe_tasks(tasks, task_reader.take_usage_observations(), time.time())
                    snapshot['historyError'] = None
                except sqlite3.Error:
                    history.db.rollback()
                    snapshot['historyError'] = '用量历史暂不可写，请检查磁盘空间。'
                snapshot['tasks'] = tasks
                snapshot['taskError'] = None
            except Exception as error:
                snapshot['taskError'] = f'任务状态暂不可用 · {type(error).__name__}'
                snapshot['tasks'] = []
            # Configuration and manual refresh must still work without a task database.
            watcher.set_paths(task_reader.watched_paths | {
                config_path, directory / 'keyboard.json', directory / 'task-attention.json', directory / 'quota-refresh-request.json'})
            got_quota = False
            while True:
                try:
                    kind, value, at = inbox.get_nowait()
                except queue.Empty:
                    break
                got_quota = kind in ('quota', 'error') or got_quota
                quota_seen = quota_seen or got_quota
                # An empty response is not a new quota sample. Preserve the last
                # usable windows until a complete response arrives.
                if kind == 'quota' and not normalize(value):
                    kind, value = 'error', '服务未提供额度窗口'
                if kind == 'quota':
                    first_quota_failure = None
                    last_quota = value
                    result = history.observe(value, at)
                    if snapshot.get('accountKey') not in (None, result['accountKey']):
                        snapshot['events'] = []
                        snapshot.update(usage=None, usageAt=0, usageError='正在读取当前账号用量')
                    snapshot.update({k: v for k, v in result.items() if k != 'newEvents'})
                    snapshot['quotaAccount'] = value.get('quotaAccount')
                    snapshot['events'].extend(result['newEvents'])
                    snapshot['quotaAt'] = at
                    snapshot['quotaError'] = None if snapshot['windows'] else '服务未提供额度窗口'
                    preferences = read_json(config_path).get('quotaNotificationSettings', {})
                    if remote is not None and isinstance(preferences, dict):
                        receipt = read_json(directory / f"quota-reset-{snapshot['accountKey']}.json")
                        try:
                            remote.observe(snapshot, preferences, time.time(), receipt)
                        except Exception:
                            # Optional remote delivery must not invalidate a successful quota read.
                            remote_status(directory, 'failed', '无法记录重置通知，请重新启动监控。', at)
                elif kind == 'usage':
                    apply_account_usage(snapshot, value, at)
                elif kind == 'antigravity':
                    snapshot['antigravity'] = value
                elif kind == 'antigravity_off':
                    antigravity_active = False
                    snapshot.pop('antigravity', None)
                elif kind == 'quota_push':
                    if last_quota:
                        last_quota = merge_quota_push(last_quota, value)
                        result = history.observe(last_quota, at, record_credit=False)
                        snapshot.update({k: v for k, v in result.items() if k != 'newEvents'})
                        snapshot['events'].extend(result['newEvents'])
                    # Only full reads establish freshness for all windows.
                elif kind == 'account_changed':
                    last_quota = None
                    if remote is not None:
                        remote.invalidate()
                    snapshot.update(quotaError='账号状态变化，正在重新读取', quotaAccount=None, usage=None, usageAt=0,
                                    usageError='正在读取当前账号用量')
                else:
                    if first_quota_failure is None:
                        first_quota_failure = at
                    if remote is not None:
                        remote.invalidate()
            now = time.time()
            config = read_json(config_path)
            settings = config.get('windowSettings', {})
            enabled = antigravity_enabled(settings)
            if enabled != antigravity_active or (enabled and manual_refresh):
                antigravity_active = enabled
                refresh_antigravity.set()
            if not enabled:
                snapshot.pop('antigravity', None)
            minutes = settings.get('quotaGraceMinutes', 5) if isinstance(settings, dict) else 5
            if not isinstance(minutes, (int, float)) or isinstance(minutes, bool) or not 1 <= minutes <= 30:
                minutes = 5
            snapshot['quotaGraceSeconds'] = minutes * 60
            if first_quota_failure is not None:
                snapshot['quotaError'] = quota_sync_error(first_quota_failure, now, 0 if args.once else minutes * 60, bool(snapshot['windows']))
            snapshot['generatedAt'] = now
            snapshot['refreshPolicy'] = {'quotaSeconds': quota_interval(snapshot['tasks']),
                                         'tasks': 'filesystem' if watcher.queue else 'polling'}
            snapshot['events'] = [e for e in snapshot['events'] if now-e['at'] < 86400][-20:]
            snapshot['keyboard'] = load(directory / 'keyboard.json', {'status': 'off', 'message': '灯光未启动'})
            if keyboard and keyboard.poll() is not None:
                snapshot['keyboard'] = {'status': 'error', 'message': '灯光进程已退出；请重新启动监控',
                                        'provider': 'hidpp' if config.get('keyboardProvider') == 'hidpp' else 'ghub'}
            publisher.publish(snapshot)
            if args.once and ((quota_seen and not sampler.is_alive()) or time.monotonic()>deadline):
                print(json.dumps(snapshot, ensure_ascii=False))
                if snapshot['quotaError']:
                    raise SystemExit(1)
                break
            if args.once:
                stop.wait(1)
            else:
                # At most one rescan per second during token streaming; idle wakeups are sparse.
                stop.wait(1)
                wait_seconds = publisher.remaining(time.time())
                if approval_deadlines:
                    wait_seconds = min(wait_seconds, max(0, min(approval_deadlines)-time.time()))
                wake.wait(wait_seconds)
    finally:
        stop.set()
        refresh_quota.set()
        refresh_antigravity.set()
        watcher.close()
        if keyboard and keyboard.poll() is None:
            keyboard.terminate()
            try:
                keyboard.wait(timeout=12)
            except subprocess.TimeoutExpired:
                keyboard.kill();keyboard.wait()
        server.close()
        sampler.join(timeout=2)
        if antigravity_sampler is not None:
            antigravity_sampler.join(timeout=2)
        history.close()
        lock.close()


def main():
    parser = argparse.ArgumentParser(description='Codex Pulse 本机额度与任务监控')
    parser.add_argument('--data-dir', default=str(Path.home() / 'Library/Application Support/CodexPulse'))
    parser.add_argument('--codex')
    parser.add_argument('--node')
    parser.add_argument('--antigravity-cli')
    parser.add_argument('--parent', type=int)
    parser.add_argument('--once', action='store_true')
    run(parser.parse_args())


if __name__ == '__main__':
    main()
