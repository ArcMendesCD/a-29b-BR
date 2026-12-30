"""Links the Discord forums (#bugs and #suggestions) to the GitHub issues.

Discord post marked Confirmed/Approved by the team -> new GitHub issue, and the link is posted in the thread.
New GitHub issue -> new Discord post named "#<number> <title>".
Issue closed or reopened -> status tag and a message in the thread.
"""
import json, os, re, sys, time, urllib.error, urllib.parse, urllib.request

GUILD = '1587680611534119077'
FIRST_ISSUE = 80  # older issues are not posted by this script
FORUMS = {
    'bugs': {'go': 'Confirmed', 'done': 'Fixed', 'label': 'bug'},
    'suggestions': {'go': 'Approved', 'done': 'Done', 'label': 'enhancement'},
}
STATUS = ('New', 'Need info', 'Closed')
LABELS = {'Cockpit': 'cockpit', 'Flight model': 'flight-model', '3D and textures': '3d'}
MARK = re.compile(r'\A<!-- discord-thread:(\d+) -->')
ROBOT = 'github-actions[bot]'


def call(url, headers, method='GET', data=None):
    body = None if data is None else json.dumps(data).encode()
    for _ in range(6):
        req = urllib.request.Request(url, data=body, method=method, headers={'Content-Type': 'application/json', **headers})
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                raw = r.read()
                return json.loads(raw) if raw else None
        except urllib.error.HTTPError as e:
            if e.code == 404 and method == 'GET':
                return None
            if e.code != 429:
                sys.exit(f'{method} {urllib.parse.urlsplit(url).path} answered {e.code}')
            time.sleep(min(float(e.headers.get('Retry-After') or 2), 60) + 0.5)
    sys.exit('Too many requests, the next run tries again')


def discord(path, method='GET', data=None):
    return call('https://discord.com/api/v10' + path, {'Authorization': 'Bot ' + os.environ['DISCORD_BOT_TOKEN'],
                'User-Agent': 'DiscordBot (https://discord.com, 1.0)'}, method, data)


def github(path, method='GET', data=None):
    return call(f"https://api.github.com/repos/{os.environ['GITHUB_REPOSITORY']}{path}", {
        'Authorization': 'Bearer ' + os.environ['GITHUB_TOKEN'], 'Accept': 'application/vnd.github+json',
        'User-Agent': 'discord-issues/1.0'}, method, data)


def all_issues():
    out, page = [], 1
    while True:
        part = github(f'/issues?state=all&per_page=100&page={page}') or []
        out += [i for i in part if 'pull_request' not in i]
        if len(part) < 100:
            return out
        page += 1


def all_threads(forum, active):
    out, before = [t for t in active if t.get('parent_id') == forum], ''
    while True:
        part = discord(f'/channels/{forum}/threads/archived/public?limit=100{before}') or {'threads': []}
        out += part['threads']
        if not part.get('has_more') or not part['threads']:
            return out
        before = '&before=' + urllib.parse.quote(part['threads'][-1]['thread_metadata']['archive_timestamp'])


def say(thread, text):
    discord(f'/channels/{thread}/messages', 'POST', {'content': text, 'flags': 4, 'allowed_mentions': {'parse': []}})


def quiet(text):
    """No @mention from Discord may notify somebody on GitHub."""
    return text.replace('@', '@\u200b')


def sync():
    me = discord('/users/@me')['id']
    forums = {c['name']: c for c in discord(f'/guilds/{GUILD}/channels') if c['type'] == 15 and c['name'] in FORUMS}
    if len(forums) != len(FORUMS):
        sys.exit('Forum not found on the server')
    active = discord(f'/guilds/{GUILD}/threads/active')['threads']
    issues = all_issues()
    by_number = {i['number']: i for i in issues}
    by_thread = {}
    for i in issues:  # only trust the mark in issues made by this script
        m = MARK.match(i.get('body') or '') if i['user']['login'] == ROBOT else None
        if m:
            by_thread[m.group(1)] = i
    linked = {i['number'] for i in by_thread.values()}

    for name, forum in forums.items():
        conf = FORUMS[name]
        ids = {t['name']: t['id'] for t in forum['available_tags']}
        names = {v: k for k, v in ids.items()}
        states = {*STATUS, conf['go'], conf['done']}

        def set_status(thread, status):
            keep = [x for x in thread.get('applied_tags', []) if names.get(x) not in states]
            discord(f"/channels/{thread['id']}", 'PATCH', {'archived': False, 'applied_tags': [ids[status]] + keep[:4]})

        for t in all_threads(forum['id'], active):
            tags = {names.get(x) for x in t.get('applied_tags', [])}
            own = re.match(r'#(\d+) ', t['name']) if t['owner_id'] == me else None
            issue = by_number.get(int(own.group(1))) if own else by_thread.get(t['id'])
            if own:
                linked.add(int(own.group(1)))
            if issue is None:
                if own:
                    continue
                if conf['go'] in tags:
                    first = discord(f"/channels/{t['id']}/messages/{t['id']}") or {}
                    system = sorted(x for x in tags if x and x not in states)
                    link = f"https://discord.com/channels/{GUILD}/{t['id']}"
                    text = quiet(first.get('content') or '').strip() or '_See the post on Discord._'
                    files = '\n\n_The post has files or pictures._' if first.get('attachments') else ''
                    body = (f"<!-- discord-thread:{t['id']} -->\n{text}{files}\n\n---\n"
                            f"Reported on Discord: {link}\nSystem: {', '.join(system) or 'not set'}")
                    issue = github('/issues', 'POST', {'title': quiet(t['name']), 'body': body, 'labels':
                                   [conf['label']] + [LABELS[x] for x in system if x in LABELS]})
                    linked.add(issue['number'])
                    say(t['id'], f"**{conf['go']}.** Follow it on GitHub: {issue['html_url']}")
                    print('issue', issue['number'], 'from Discord')
                elif not tags & states and not t.get('flags', 0) & 2:  # 2 = pinned post
                    set_status(t, 'New')
                continue
            if issue['state'] == 'closed':
                status = 'Closed' if issue.get('state_reason') in ('not_planned', 'duplicate') else conf['done']
                if not tags & {'Closed', conf['done']}:
                    set_status(t, status)
                    say(t['id'], f"**{status}.** The issue was closed on GitHub: {issue['html_url']}")
                    print('thread of', issue['number'], status)
            elif issue.get('state_reason') == 'reopened' and tags & {'Closed', conf['done']}:
                set_status(t, conf['go'])
                say(t['id'], f"The issue was opened again on GitHub: {issue['html_url']}")
                print('thread of', issue['number'], 'opened again')

    for i in sorted(issues, key=lambda i: i['number']):
        if i['number'] < FIRST_ISSUE or i['state'] != 'open' or i['number'] in linked or i['user']['login'] == ROBOT:
            continue
        labels = {x['name'] for x in i['labels']}
        post_issue(forums['suggestions' if 'enhancement' in labels else 'bugs'], i['number'], i['title'], i['html_url'], labels, 'New')


def post_issue(forum, number, title, url, labels, status):
    ids = {t['name']: t['id'] for t in forum['available_tags']}
    tags = [ids[status]] + [ids[k] for k, v in LABELS.items() if v in labels]
    discord(f"/channels/{forum['id']}/threads", 'POST', {'name': f'#{number} {title}'[:100], 'applied_tags': tags[:5],
            'message': {'content': f'Opened on GitHub: {url}', 'allowed_mentions': {'parse': []}}})
    print('Discord post for issue', number)


if __name__ == '__main__':
    sync()
