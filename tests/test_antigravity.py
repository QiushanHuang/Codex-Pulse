import unittest

from codex_pulse.antigravity import RecentQuotaSamples, parse_usage, supports_usage


class AntigravityUsageTests(unittest.TestCase):
    def test_preserves_shared_limits_specialized_groups_and_real_zero(self):
        report = {'status': 'SUCCESS', 'command': {'name': 'usage', 'data': {'groups': [
            {'name': 'Gemini Models', 'buckets': [
                {'id': 'gemini-weekly', 'window': 'weekly', 'remaining_fraction': 0.99},
                {'id': 'gemini-5h', 'window': '5h', 'remaining_fraction': 0.96,
                 'reset_time': '2026-11-26T12:00:00Z'}]},
            {'name': 'Claude and GPT models', 'buckets': [
                {'id': '3p-weekly', 'window': 'weekly', 'remaining_fraction': 0},
                {'id': '3p-5h', 'window': '5h', 'remaining_fraction': 1, 'disabled': True}]},
            {'name': 'Gemini Argon', 'buckets': [
                {'id': 'gemini-argon-weekly', 'window': 'weekly', 'remaining_fraction': 0.43}]},
        ]}}}
        groups = parse_usage(report)
        self.assertEqual([group['id'] for group in groups], ['gemini', 'claude-gpt', 'gemini-argon-weekly'])
        self.assertEqual([w['remaining'] for w in groups[0]['windows']], [99, 96])
        self.assertEqual(groups[0]['windows'][1]['reset'], 1795694400)
        self.assertEqual([w['remaining'] for w in groups[1]['windows']], [0])

    def test_rejects_model_reply_and_validates_cli_version(self):
        self.assertEqual(parse_usage({'status': 'SUCCESS', 'response': '100%'}), [])
        self.assertFalse(supports_usage('1.1.10'))
        self.assertFalse(supports_usage('2.0.0-preview'))
        self.assertTrue(supports_usage('1.1.11\n'))
        self.assertTrue(supports_usage('agy version 1.2.3'))

class RecentQuotaSampleTests(unittest.TestCase):
    def test_rates_and_history_are_separate_for_each_quota_window(self):
        recent=RecentQuotaSamples()
        groups=[{'id':'gemini','name':'Gemini Models','windows':[
            {'id':'weekly','remaining':99,'reset':8000},
            {'id':'5h','remaining':96,'reset':1800},
        ]}]
        recent.observe(groups,0)
        self.assertNotIn('history',groups[0]['windows'][0])
        groups[0]['windows'][0]['remaining']=98
        groups[0]['windows'][1]['remaining']=93
        weekly,session=recent.observe(groups,360)[0]['windows']
        self.assertEqual([weekly['burnRate'],session['burnRate']],[10,30])
        self.assertEqual([p['remaining'] for p in session['history']],[96,93])
        groups[0]['windows'][1].update(remaining=100,reset=2200)
        reset=recent.observe(groups,420)[0]['windows'][1]
        self.assertIsNone(reset['burnRate'])
        self.assertEqual(reset['history'],[{'at':420,'remaining':100}])

    def test_unknown_deadline_and_failed_samples_do_not_join_unverified_series(self):
        recent=RecentQuotaSamples()
        groups=[{'id':'claude-gpt','name':'Claude and GPT models','windows':[
            {'id':'weekly','remaining':100,'reset':None},
        ]}]
        recent.observe(groups,0)
        self.assertEqual(len(recent.observe(groups,360)[0]['windows'][0]['history']),2)
        groups[0]['windows'][0]['remaining']=99
        latest=recent.observe(groups,420)[0]['windows'][0]
        self.assertEqual(len(latest['history']),1)
        self.assertIsNone(latest['burnRate'])
        recent.observe([],480)
        self.assertEqual(len(recent.observe(groups,540)[0]['windows'][0]['history']),1)
