import queue
import signal
import tempfile
import threading
from pathlib import Path
from types import SimpleNamespace
import unittest
from unittest.mock import Mock, patch
from codex_pulse import monitor
from codex_pulse.monitor import History, quota_sync_error
from codex_pulse.core import normalize_quota_account
from test_core import usage


class SnapshotPublisherTests(unittest.TestCase):
    def test_noop_wakes_keep_heartbeat_and_changes_publish_without_delay(self):
        with tempfile.TemporaryDirectory() as d:
            path = Path(d)/'snapshot.json'
            writer = monitor.SnapshotPublisher(path)
            data = dict(generatedAt=100, events=[], quotaAt=90, tasks=[])
            self.assertTrue(writer.publish(data))
            for t in (101, 110, 114):
                data['generatedAt'] = t
                self.assertFalse(writer.publish(data))
                self.assertEqual(writer.remaining(t), 115-t)
            data['generatedAt'] = 115
            self.assertTrue(writer.publish(data))
            self.assertEqual(monitor.load(path, {})['quotaAt'], 90)
            data['generatedAt'] = 116
            data['events'].append(dict(kind='completed', at=116))
            self.assertTrue(writer.publish(data))
            data['generatedAt'] = 117
            data['taskError'] = 'offline'
            self.assertTrue(writer.publish(data))
            data['generatedAt'] = 110  # clock correction
            self.assertTrue(writer.publish(data))
            path.unlink()
            self.assertTrue(writer.publish(data))
            self.assertEqual(monitor.load(path, {}), data)

    def test_failed_write_cannot_suppress_retry(self):
        with tempfile.TemporaryDirectory() as d:
            writer = monitor.SnapshotPublisher(Path(d)/'snapshot.json')
            data = dict(generatedAt=100, events=[])
            self.assertTrue(writer.publish(data))
            data.update(generatedAt=101, quotaAt=101)
            with patch('codex_pulse.monitor.atomic', side_effect=OSError):
                with self.assertRaises(OSError):
                    writer.publish(data)
            self.assertTrue(writer.publish(data))


class MonitorWorkerTests(unittest.TestCase):
    def test_optional_sampler_sleeps_until_enabled_and_checks_opt_in_at_use(self):
        with tempfile.TemporaryDirectory() as d:
            config = Path(d)/'config.json'
            reader, refresh = Mock(), Mock()
            reader.read.return_value = []
            stop, wake, inbox = threading.Event(), threading.Event(), queue.Queue()
            delays = []
            def wait(delay):
                delays.append(delay)
                if len(delays) == 5:
                    stop.set()
                monitor.atomic(config, {'windowSettings': {'antigravityEnabled': len(delays) in (2,3)}})
            refresh.wait.side_effect = wait
            monitor.sample_antigravity(reader, config, stop, refresh, inbox, wake)
            self.assertEqual(delays, [None, None, 120, 120, None])
            self.assertEqual(reader.read.call_count, 2)
            self.assertTrue(wake.is_set())
            self.assertEqual([inbox.get_nowait()[0] for _ in range(4)],
                             ['antigravity_off', 'antigravity', 'antigravity', 'antigravity_off'])

    def test_parent_exit_and_hangup_stop_workers_with_unavailable_tasks(self):
        for shutdown in ('parent', 'hangup'):
            with self.subTest(shutdown=shutdown), tempfile.TemporaryDirectory() as d:
                root = Path(d).resolve()
                args = SimpleNamespace(data_dir=d, once=False, parent=10, node=None, codex=None)
                handlers = {}
                parents = iter([10, 10, 11])  # lock, first scan, second scan
                watched = []
                def arm(paths):
                    watched.append(paths)
                    if shutdown == 'hangup':
                        handlers[signal.SIGHUP]()
                    else:
                        watcher.call_args.args[0].set()  # a filesystem wake before the next parent check
                with patch.object(monitor.signal, 'signal', side_effect=handlers.__setitem__), \
                     patch.object(monitor.os, 'umask'), \
                     patch.object(monitor.os, 'getppid', side_effect=lambda: next(parents)), \
                     patch.object(monitor, 'AppServer') as server, \
                     patch.object(monitor, 'LocalTasks') as tasks, \
                     patch.object(monitor, 'UsageReader') as optional, \
                     patch.object(monitor, 'RemoteNotifications'), \
                     patch.object(monitor, 'FileWake') as watcher, \
                     patch.object(monitor.shutil, 'which', return_value=None):
                    server.return_value.call.side_effect = OSError()
                    tasks.return_value.read.side_effect = OSError()
                    tasks.return_value.watched_paths = set()
                    watcher.return_value.set_paths.side_effect = arm
                    monitor.run(args)
                    self.assertIn(root/'config.json', watched[0])
                    self.assertIn(root/'keyboard.json', watched[0])
                    self.assertIn(root/'quota-refresh-request.json', watched[0])
                    watcher.return_value.close.assert_called_once()
                    server.return_value.close.assert_called()
                    optional.return_value.read.assert_not_called()


class HistoryTests(unittest.TestCase):
    def test_preview_account_metadata_is_masked_and_allowlisted(self):
        account = {'email': 'sample7@Example.com', 'planType': 'plus', 'token': 'ignored'}
        self.assertEqual(normalize_quota_account(account), {'maskedEmail': 's***7@example.com', 'plan': 'Plus'})
        self.assertEqual(normalize_quota_account({'email': 'ab@example.com', 'planType': 'unrecognized'}),
                         {'maskedEmail': 'a***@example.com', 'plan': None})
        self.assertIsNone(normalize_quota_account({'email': 'not-an-email', 'planType': ['pro']}))
        self.assertIsNone(normalize_quota_account(None))
    def test_sync_error_waits_for_grace_period_and_preserves_missing_data_warning(self):
        self.assertIsNone(quota_sync_error(100, 200, 300, True))
        self.assertIsNotNone(quota_sync_error(100, 400, 300, True))
        self.assertIsNotNone(quota_sync_error(100, 101, 300, False))
    def test_history_warms_up_and_persists_across_restart(self):
        with tempfile.TemporaryDirectory() as d:
            h = History(Path(d) / 'history.sqlite')
            h.observe(usage(10), 100)
            out = h.observe(usage(12), 700)
            self.assertEqual(out['windows'][0]['burnRate'], 12)
            h.close()
            h = History(Path(d) / 'history.sqlite')
            out = h.observe(usage(13), 1000)
            self.assertEqual(out['windows'][0]['burnRate'], 12)
            h.close()

    def test_switching_accounts_cannot_create_reset(self):
        with tempfile.TemporaryDirectory() as d:
            h = History(Path(d) / 'history.sqlite')
            h.observe(usage(95), 100)
            other = usage(0)
            other['accountId'] = 'account-B'
            out = h.observe(other, 700)
            self.assertEqual(out['newEvents'], [])
            self.assertIsNone(out['windows'][0]['burnRate'])
            h.close()


if __name__ == '__main__':
    unittest.main()
