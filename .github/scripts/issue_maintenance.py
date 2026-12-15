"""Close only expressly waiting reports, after a real request and 14 quiet days."""
import datetime as dt
import json
import os
import subprocess

WAIT = 'waiting-for-reporter'
MARK = '<!-- inir:waiting-for-reporter -->'
PROTECTED = {'confirmed', 'fixed-in-prerelease', 'needs-hardware', 'awaiting-release'}
MAINTAINERS = {'OWNER', 'MEMBER', 'COLLABORATOR'}
GRACE = dt.timedelta(days=14)


def timestamp(value):
    return dt.datetime.fromisoformat(value.replace('Z', '+00:00'))


def eligible(issue):
    labels = {label['name'] for label in issue.get('labels', [])}
    return issue['state'] == 'open' and 'pull_request' not in issue and WAIT in labels and not labels.intersection(PROTECTED)


def decision(issue, events, comments, now):
    if not eligible(issue):
        return 'skip'
    labels = [timestamp(e['created_at']) for e in events if e.get('event') == 'labeled' and e.get('label', {}).get('name') == WAIT]
    if not labels:
        return 'skip'
    labelled = max(labels)
    # Require a fresh, explicit maintainer request (not an old or accidental label).
    requests = [c for c in comments if c.get('author_association') in MAINTAINERS and MARK in (c.get('body') or '') and timestamp(c['created_at']) >= labelled - dt.timedelta(hours=1)]
    if not requests:
        return 'skip'
    def order(comment):
        return timestamp(comment['created_at']), comment.get('id', 0)
    request = max(requests, key=order)
    requested = timestamp(request['created_at'])
    reporter = issue.get('user', {}).get('login')
    if any(order(c) > order(request) and c.get('user', {}).get('type') != 'Bot' and ((reporter and c.get('user', {}).get('login') == reporter) or c.get('author_association') not in MAINTAINERS) for c in comments):
        return 'reply'
    if now - max(labelled, requested, timestamp(issue['updated_at'])) >= GRACE:
        return 'close'
    return 'skip'


def api(path, *args, pages=False):
    command = ['gh', 'api', path, *args]
    if pages:
        command += ['--paginate', '--slurp']
    output = subprocess.check_output(command, text=True)
    if not output.strip():
        return None
    data = json.loads(output)
    return [item for page in data for item in page] if pages else data


def inspect(repo, number):
    path = f'repos/{repo}/issues/{number}'
    issue = api(path)
    if not eligible(issue):
        return issue, 'skip'
    events = api(path + '/events?per_page=100', pages=True)
    comments = api(path + '/comments?per_page=100', pages=True)
    return issue, decision(issue, events, comments, dt.datetime.now(dt.timezone.utc))


def main():
    repo = os.environ['GH_REPO']
    event_name = os.environ.get('GITHUB_EVENT_NAME', '')
    event = json.load(open(os.environ['GITHUB_EVENT_PATH'])) if os.environ.get('GITHUB_EVENT_PATH') else {}
    if event_name in ('issue_comment', 'issues'):
        issue = event.get('issue', {})
        if not issue or not eligible(issue) or event.get('sender', {}).get('type') == 'Bot':
            return
        # An author editing the report itself also stops the clock. Never execute issue text.
        if event_name == 'issues':
            if event.get('sender', {}).get('login') == issue.get('user', {}).get('login'):
                path = f'repos/{repo}/issues/{issue["number"]}'
                if eligible(api(path)):
                    api(path + '/labels/' + WAIT, '--method', 'DELETE')
            return
        numbers = [issue['number']]
    else:
        numbers = [i['number'] for i in api(f'repos/{repo}/issues?state=open&labels={WAIT}&per_page=100', pages=True) if eligible(i)]
    for number in numbers:
        issue, action = inspect(repo, number)
        path = f'repos/{repo}/issues/{number}'
        if action == 'reply':
            if eligible(api(path)):
                api(path + '/labels/' + WAIT, '--method', 'DELETE')
                print(f'#{number}: reply received; awaiting maintainer review')
        elif action == 'close' and event_name not in ('issue_comment', 'issues'):
            # Recheck just before changing state: any intervening activity defers closure.
            latest, again = inspect(repo, number)
            if again != 'close' or latest['updated_at'] != issue['updated_at']:
                continue
            api(path, '--method', 'PATCH', '-f', 'state=closed', '-f', 'state_reason=not_planned')
            api(path + '/comments', '--method', 'POST', '-f', 'body=Closing because the requested diagnostic information has not been provided after 14 days. This is not a determination that the bug does not exist. If you can reproduce it with the requested evidence, please comment here so we can reconsider it.\n\n— Hikari (AI assistant)')
            api(path + '/labels/' + WAIT, '--method', 'DELETE')
            print(f'#{number}: closed for missing information')


if __name__ == '__main__':
    main()
