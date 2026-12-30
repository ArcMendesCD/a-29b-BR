"""Posts a published release on Discord: a summary in #announcements and the full list of changes in #changelog."""
import json, os, re, sys, time, urllib.error, urllib.request

LIMIT = 1900


def sections(body):
    body = body.replace('\r\n', '\n')
    parts = re.split(r'(?m)^## +(.+)$', body)
    return [(parts[i].strip(), parts[i + 1].strip()) for i in range(1, len(parts) - 1, 2)]


def split(text):
    out = ['']
    for line in text.split('\n'):
        while len(line) > LIMIT:
            out.append(line[:LIMIT]); line = line[LIMIT:]
        if len(out[-1]) + len(line) + 1 > LIMIT:
            out.append('')
        out[-1] += line + '\n'
    return [p.strip() for p in out if p.strip()]


def messages(release):
    title, url = release.get('name') or release['tag_name'], release['html_url']
    parts = sections(release.get('body') or '')
    short = next((t for n, t in parts if n.lower() == 'in short'), '')
    note = '**Test build.** It may have problems.\n' if release.get('prerelease') else ''
    summary = f'# {title}\n{note}{short}\n\n**Download:** {url}'
    if len(summary) > LIMIT:
        summary = f'# {title}\n{note}\n**Download:** {url}'
    skip = ('in short', 'installation')
    changes = '\n\n'.join(f'**{n}**\n{t}' for n, t in parts if n.lower() not in skip) or short
    changes = re.sub(r'(?m)^#{3,} +(.+)$', r'__\1__', changes)
    changes = re.sub(r'\n{2,}(?=- )', '\n', changes)
    return [summary], split(f'## {title}\n{note}{changes}\n\nFull notes: <{url}>')


def post(hook, text):
    data = json.dumps({'content': text, 'username': 'A-29B Releases', 'flags': 4, 'allowed_mentions': {'parse': []}}).encode()
    for _ in range(5):
        req = urllib.request.Request(hook + '?wait=true', data=data, method='POST',
                                     headers={'Content-Type': 'application/json', 'User-Agent': 'a-29b-release-notice/1.0'})
        try:
            urllib.request.urlopen(req, timeout=30).read()
            return
        except urllib.error.HTTPError as e:
            if e.code != 429:
                sys.exit(f'Discord answered {e.code}')  # never print the address: it is a secret
            time.sleep(float(e.headers.get('Retry-After') or 2) + 0.5)
    sys.exit('Discord is busy, run the job again')


if __name__ == '__main__':
    with open(os.environ['GITHUB_EVENT_PATH'], encoding='utf-8') as f:
        news, changes = messages(json.load(f)['release'])
    for name, texts in (('DISCORD_WEBHOOK_ANNOUNCEMENTS', news), ('DISCORD_WEBHOOK_CHANGELOG', changes)):
        hook = os.environ.get(name, '').strip()
        if not hook:
            print(name, 'is not set, skipped')
            continue
        for text in texts:
            post(hook, text)
            time.sleep(0.5)
        print(name, 'messages:', len(texts))
