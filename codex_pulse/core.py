"""Pure interpretation of service observations. Percentages are quota, not tokens."""
import math
import re
from datetime import date


def token_integer(value):
    return isinstance(value, int) and not isinstance(value, bool) and 0 <= value < 2**63


def normalize_quota_account(account):
    """Only persist the fields displayed in the current-account quota card."""
    if not isinstance(account, dict):
        return None
    email, plan_type = account.get('email'), account.get('planType')
    masked = None
    if isinstance(email, str) and 0 < len(email) <= 254:
        match = re.fullmatch(r"([A-Za-z0-9_+.'-]+)@([A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+)", email)
        if match:
            name, domain = match.groups()
            masked = name[0] + '***' + (name[-1] if len(name) > 2 else '') + '@' + domain.lower()
    plans = {'free': 'Free', 'go': 'Go', 'plus': 'Plus', 'pro': 'Pro', 'prolite': 'Pro Lite',
             'team': 'Team', 'business': 'Business', 'enterprise': 'Enterprise', 'edu': 'Edu'}
    plan = plans.get(plan_type.lower().replace('_', '').replace('-', '')) if isinstance(plan_type, str) else None
    return {'maskedEmail': masked, 'plan': plan} if masked or plan else None


def normalize_account_usage(raw):
    """Preserve server day buckets; missing dates are not observations of zero."""
    rows = raw.get('dailyUsageBuckets') if isinstance(raw, dict) else None
    if not isinstance(rows, list):
        return None
    days, seen = [], set()
    for row in rows:
        if not isinstance(row, dict):
            return None
        day, tokens = row.get('startDate'), row.get('tokens')
        try:
            if not isinstance(day, str) or len(day) != 10 or date.fromisoformat(day).isoformat() != day:
                return None
        except ValueError:
            return None
        if day in seen or not token_integer(tokens):
            return None
        seen.add(day)
        days.append({'date': day, 'tokens': tokens})
    summary = raw.get('summary') or {}
    lifetime = summary.get('lifetimeTokens') if isinstance(summary, dict) else None
    return {'days': sorted(days, key=lambda d: d['date']),
            'lifetimeTokens': lifetime if token_integer(lifetime) else None}


def apply_account_usage(snapshot, observation, at):
    if observation.get('accountKey') != snapshot.get('accountKey'):
        return
    if observation.get('usage') is not None:
        snapshot.update(usage=observation['usage'], usageAt=at, usageError=None)
    else:
        snapshot['usageError'] = observation.get('error') or '服务未提供每日用量'


def number(value):
    return isinstance(value, (int, float)) and not isinstance(value, bool) and math.isfinite(value)


def normalize_credits(raw):
    """Account credit balance, separate from quota percentages and reset coupons."""
    buckets = raw.get('rateLimitsByLimitId')
    bucket = buckets.get('codex') if isinstance(buckets, dict) else None
    if not isinstance(bucket, dict):
        bucket = raw.get('rateLimits')
    if not isinstance(bucket, dict) or bucket.get('limitId') not in (None, 'codex'):
        return None
    credits = bucket.get('credits')
    if not isinstance(credits, dict):
        return None
    balance = credits.get('balance')
    try:
        balance = float(balance) if not isinstance(balance, bool) else None
    except (ValueError, TypeError, OverflowError):
        balance = None
    return {'balance': balance if number(balance) else None,
            'unlimited': credits.get('unlimited') is True}


def normalize_reset_vouchers(raw):
    inventory = raw.get('rateLimitResetCredits')
    rows = inventory.get('credits') if isinstance(inventory, dict) else None
    if not isinstance(rows, list):
        return None
    result, seen = [], set()
    for row in rows:
        if not isinstance(row, dict) or row.get('status') != 'available':
            continue
        identity = row.get('id')
        if not isinstance(identity, str) or not 0 < len(identity) <= 256 or identity in seen:
            continue
        seen.add(identity)
        value = {'id': identity}
        for field in ('expiresAt', 'grantedAt'):
            at = row.get(field)
            value[field] = at if number(at) and 0 <= at <= 253402300799 else None
        result.append(value)
    return result


def normalize(raw):
    buckets = raw.get('rateLimitsByLimitId')
    if not isinstance(buckets, dict) or not buckets:
        legacy = raw.get('rateLimits')
        buckets = {legacy.get('limitId') or 'codex': legacy} if isinstance(legacy, dict) else {}
    result = []
    for bucket_id, bucket in buckets.items():
        if not isinstance(bucket, dict):
            continue
        for slot in ('primary', 'secondary'):
            window = bucket.get(slot)
            if not isinstance(window, dict):
                continue
            used, duration, reset = (window.get(k) for k in ('usedPercent', 'windowDurationMins', 'resetsAt'))
            if not number(used) or not number(duration) or duration <= 0:
                continue
            used = min(100, max(0, used))
            label = {300: '5 小时', 10080: '每周', 1440: '每日'}.get(duration, f'{duration:g} 分钟')
            result.append({'id': f'{bucket_id}:{duration:g}', 'bucket': bucket_id,
                           'name': bucket.get('limitName') or ('Codex' if bucket_id == 'codex' else bucket_id),
                           'label': label, 'duration': duration, 'used': used, 'remaining': 100 - used,
                           'reset': reset if number(reset) else None})
    return sorted(result, key=lambda w: (w['bucket'] != 'codex', w['bucket'], w['duration']))


def change_kind(old, new, now):
    if old['id'] != new['id']:
        return None
    a, b = old.get('reset'), new.get('reset')
    if number(a) and number(b) and b > a + 60 and now >= a:
        return 'reset'
    if new['used'] < old['used']:
        return 'recovery'
    return None


def burn_rate(points):
    if len(points) < 2:
        return None
    # Keep only the most recent continuous, monotonic segment of this window.
    segment = [points[-1]]
    for p in reversed(points[:-1]):
        nxt = segment[0]
        same_deadline = (p['reset'] == nxt['reset'] or
                         number(p['reset']) and number(nxt['reset']) and abs(p['reset']-nxt['reset']) <= 60)
        if not same_deadline or p['used'] > nxt['used'] or not 0 < nxt['at'] - p['at'] <= 600:
            break
        if points[-1]['at'] - p['at'] > 3600:
            break
        segment.insert(0, p)
    elapsed = segment[-1]['at'] - segment[0]['at']
    if elapsed < 300:
        return None
    return round((segment[-1]['used'] - segment[0]['used']) * 3600 / elapsed, 2)


def pending_questions(events):
    """Only explicit tool-request lifecycle metadata; never inspect question prose."""
    pending, turn = {}, None
    for event in events:
        kind = event.get('type')
        if kind in ('task_started', 'turn_context'):
            turn = event.get('turn_id') or turn
        elif kind == 'question_requested':
            pending[event['call_id']] = {**event, 'turn_id': event.get('turn_id') or turn}
        elif kind == 'question_returned':
            question = pending.get(event['call_id'])
            if question and not question.get('async'):
                pending.pop(event['call_id'])
        elif kind == 'question_reply':
            pending.clear()
        elif kind in ('task_complete', 'turn_aborted', 'task_failed'):
            ended = event.get('turn_id') or turn
            pending = {key: q for key, q in pending.items()
                       if q.get('turn_id') not in (None, ended)
                       or (kind == 'task_complete' and q.get('async'))}
    return list(pending.values())


def compact_task_events(events):
    anchors = [e for e in events if e['type'] in ('task_started', 'task_complete', 'task_failed', 'turn_aborted')][-1:]
    replies = [e for e in events if e['type'] == 'question_reply'][-1:]
    contexts = [e for e in events if e['type'] == 'turn_context'][-1:]
    tail = [e for e in events if e['type'] != 'question_requested'][-128:]
    retained = [e for e in anchors + replies + contexts if e not in tail] + tail + pending_questions(events)[-16:]
    return sorted(retained, key=lambda e: e['at'])


class TaskSummary:
    """Fold immutable rollout events once. Expiration always uses the current clock."""
    def __init__(self, events):
        result = {'status': 'unknown', 'at': 0, 'turnId': None}
        terminal = {'task_complete': 'completed', 'turn_aborted': 'interrupted', 'task_failed': 'failed'}
        lifecycle = {*terminal, 'task_started', 'item_started', 'item_completed', 'token_count'}
        for event in events:
            kind = event.get('type')
            if kind not in lifecycle:
                continue
            if kind in terminal:
                result = {'status': terminal[kind], 'at': event['at'], 'turnId': event.get('turn_id')}
            elif kind == 'task_started' or result['status'] not in terminal.values():
                result = {'status': 'active', 'at': event['at'], 'turnId': event.get('turn_id') or result['turnId']}
            elif event.get('turn_id') and event['turn_id'] != result['turnId']:
                result = {'status': 'active', 'at': event['at'], 'turnId': event['turn_id']}
        replies = [e['at'] for e in events if e.get('type') == 'question_reply']
        if replies:
            result['lastUserInputAt'] = max(replies)
        self.base = result
        self.questions = pending_questions(events)
        self.contexts = [e for e in events if e.get('type') == 'turn_context']

    def state(self, now):
        result = self.base.copy()
        if result['status'] == 'active' and now - result['at'] > 1800:
            result['status'] = 'unknown'
        questions = [q for q in self.questions if 0 <= now-q['at'] < 86400]
        if questions:
            q = max(questions, key=lambda e: e['at'])
            result = {**result, 'status': 'waiting_input', 'at': q['at'],
                      'turnId': q.get('turn_id') or result['turnId'], 'attentionId': q['call_id'],
                      'attentionSource': 'session', 'isRunning': bool(q.get('async') and result['status'] == 'active')}
        contexts = [e for e in self.contexts if e.get('turn_id') == result['turnId']]
        if contexts and contexts[-1].get('approval_reviewer') in ('user', 'auto_review'):
            result['approvalReviewer'] = contexts[-1]['approval_reviewer']
        return result


def task_state(events, now):
    return TaskSummary(events).state(now)
