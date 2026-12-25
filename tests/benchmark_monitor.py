"""Offline microbenchmark. Run PYTHONPATH=. python3 -B tests/benchmark_monitor.py.

One simulated wake per second, a keyboard status every 10 s, and a full quota
refresh every 15 s. Report work per scan, not wall-clock power or daemon CPU.
"""
from contextlib import closing
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import sqlite3
import statistics
import tempfile
import time
from unittest.mock import patch

from codex_pulse import monitor, usage_history
from codex_pulse.codex import LocalTasks

START = 1800057510  # straddle a UTC day boundary
SCANS = 240


def event(at, total):
    return json.dumps(dict(type='event_msg', timestamp=datetime.fromtimestamp(at, timezone.utc).isoformat(),
                           payload=dict(type='token_count', turn_id='test',
                                        info=dict(total_token_usage=dict(total_tokens=total)))))+'\n'


def fixture(root):
    sessions = root/'sessions'/'2026'/'12'/'01'
    sessions.mkdir(parents=True)
    with closing(sqlite3.connect(root/'state_5.sqlite')) as db, db:
        db.execute('CREATE TABLE threads (id,name,title,rollout_path,updated_at,archived,tokens_used)')
        for i in range(30):
            log = sessions/f'{i}.jsonl'
            db.execute('INSERT INTO threads VALUES(?,?,?,?,?,?,?)',
                       (str(i),None,f'Task {i}',str(log),START-i,0,1000))
            log.write_text(''.join(event(START-j, 1000-j) for j in reversed(range(128))))
    return sessions/'0.jsonl'


def run(stream):
    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp).resolve()
        log = fixture(root)
        path = root/'snapshot.json'
        reader = LocalTasks(root)
        # On the earlier code, use the original full history update and atomic write.
        publisher = monitor.SnapshotPublisher(path) if hasattr(monitor, 'SnapshotPublisher') else None
        db_calls, sizes, times = 0, [], []
        atomic = monitor.atomic
        digest = hashlib.sha256()

        def count_sql(_):
            nonlocal db_calls
            db_calls += 1

        def count_write(target, value):
            atomic(target, value)
            sizes.append(target.stat().st_size)

        with closing(monitor.History(root/'history.sqlite')) as history:
            record = getattr(history, 'observe_tasks',
                             lambda *args: usage_history.observe_tasks(history.db, *args))
            record(reader.read(), reader.take_usage_observations(), START)
            history.db.set_trace_callback(count_sql)
            windows = [dict(id=i, remaining=98,
                            history=[dict(at=START-15*j, remaining=98+j*.01) for j in reversed(range(240))])
                       for i in range(2)]
            with patch.object(monitor, 'atomic', count_write), patch.object(time, 'time', lambda: now):
                for step in range(SCANS):
                    now = START+step+1
                    if stream:
                        with log.open('a') as f:
                            f.write(event(now, 1000+step//2))  # include explicit repeats
                    tick = time.process_time_ns()
                    tasks = reader.read()
                    record(tasks, reader.take_usage_observations(), now)
                    data = dict(generatedAt=now, events=[], tasks=tasks, windows=windows,
                                quotaAt=START+step//15*15, keyboard=dict(status='off', at=START+step//10*10))
                    if publisher:
                        publisher.publish(data)
                    else:
                        monitor.atomic(path, data)
                    times.append(time.process_time_ns()-tick)
                    # Every visible state must agree, even when no file was written.
                    visible = json.loads(path.read_bytes())
                    assert 0 <= now-visible.pop('generatedAt') < 15
                    data.pop('generatedAt')
                    assert visible == data
                    digest.update(json.dumps(visible, sort_keys=True).encode())
            history.db.set_trace_callback(None)
            rows = history.db.execute('SELECT * FROM task_token_observations ORDER BY rowid').fetchall()
            digest.update(json.dumps(rows).encode())
        return dict(mode='stream' if stream else 'stable', scans=SCANS, rows=len(rows), sql=db_calls,
                    writes=len(sizes), bytes=sum(sizes), median_cpu_us=round(statistics.median(times)/1000),
                    content_hash=digest.hexdigest())


if __name__ == '__main__':
    for streaming in (False, True):
        print(json.dumps(run(streaming)), flush=True)
