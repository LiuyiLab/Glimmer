"""Fail closed before publishing. No network and no matched text in diagnostics."""
import argparse, base64, hashlib, os, re, subprocess, sys, zipfile, io
from pathlib import Path
from xml.etree import ElementTree

ROOT = Path(__file__).resolve().parent
os.chdir(ROOT)
reviewed = set((ROOT/'privacy-reviewed.sha256').read_text().split())
private = ROOT/'.privacy-local'
words = private.read_text(encoding='utf8').splitlines() if private.exists() else []
if len(Path.home().name) >= 5 and Path.home().name.lower() not in ('runner','runneradmin','admin','administrator','developer','github','public','build','ubuntu'):
    words.append(Path.home().name)
words = [w.strip().casefold() for w in words if w.strip()]
rules = {
    'credential': r'(?:gh[pousr]_|github_pat_|hf_|sk-|AKIA|xox[bpars]-)[A-Za-z0-9_-]{18,}|-----BEGIN (?:\w+ )?PRIVATE KEY|(?:api[_-]?key|password|access[_-]?token|secret)\s*[:=]\s*["\x27][A-Za-z0-9+/._=-]{12,}["\x27]',
    'home path': r'(?<![\w.])/(?:Users|home)/[\w.-]+/|[A-Z]:[\\/]+Users[\\/]+[a-z0-9._-]+[\\/]|local\.[a-z0-9_-]+\.museglimmer',
    'contact': r'(?<!\d)1[3-9]\d{9}(?!\d)|(?<!\d)\d{17}[\dX](?!\d)|(?:患者姓名|病案号|住院号)\s*[:：]\s*(?:\d{5,}|[\u4e00-\u9fff]{2,4}(?:\s|，))',
    'device': r'\bM[1-9]\s+(?:Pro|Max|Ultra)[、, ]+\d+\s*GB',
}
mail = re.compile(r'[\w.+-]+@[\w.-]+\.[a-zA-Z]{2,}\b')
allowed = {'contributors@project.invalid','noreply@anthropic.com'}
media = {'.png','.jpg','.jpeg','.webp','.gif','.ico','.icns','.xlsx','.xls','.ppt','.pptx','.pdf','.docx','.mp4','.zip'}
blocked = {'.fts17','.fts18','.sqlite-wal','.sqlite-shm','.gguf','.db','.sqlite','.sqlite3','.log','.key','.pem','.p12','.dmg','.bundle','.bak','.pfx','.kdbx'}
failures = set()
count = 0

def fail(label, reason):
    failures.add((label, reason))

def public_commit_metadata(s):
    # Recognize only GitHub's exact public identity lines in commit headers.
    header, sep, message = s.partition('\n\n')
    owner = r'[L]iuyiLab'
    stamp = r' (\d+ [+-]\d{4})$'
    header = re.sub(r'(?m)^committer GitHub <noreply@github\.com>'+stamp, r'committer GitHub \1', header)
    line = r'(?m)^(author|committer) (?:'+owner+r'|Project Contributors) <51122056\+'+owner+r'@users\.noreply\.github\.com>'+stamp
    header = re.sub(line, r'\1 public-owner \2', header)
    message = re.sub(r'(?m)^(?:    )?Update public links for '+owner+r'$', 'Update public links for public-owner', message)
    return header + sep + message

def package_lower(data):
    # Normalize the two fixed public guide links only. Also scan for home
    # directories, private terms and credentials everywhere else.
    for enc in ('utf8','utf-16le'):
        for suffix in ('/blob/main/docs/models.md',''):
            url = ('https://github.com/' + 'L' + 'iuyiLab/Glimmer' + suffix).encode(enc)
            end = '\0'.encode(enc)
            data = data.replace(url+end,b'<project>'+end)
    return data.lower()

def text(s, label):
    images = re.compile(r'data:image/[^;,]+;base64,([a-zA-Z0-9+/=]+)')
    for value in images.findall(s):
        approve(base64.b64decode(value,validate=True),label)
    s = images.sub('',s)
    # Only the public project namespace is exempt from the local word
    # match. Retain URL suffixes, file paths and all other privacy checks.
    project = r'(?:Glimmer|Muse-Glimmer(?:-Mac|-Windows)?)'
    owner = (r'(?:(?<=https://github\.com/)|(?<=https://raw\.githubusercontent\.com/))'
             r'[L]iuyiLab(?=/'+project+r'(?:[/#")\s]|$))'
             r'|(?<=https://)[l]iuyilab(?=\.github\.io/'+project+r'/)'
             r'|(?<=https://)[l]iuyilab(?=\.github\.io/glimmer/#film\))'
             r'|(?<=https://cdn\.jsdelivr\.net/gh/)[L]iuyiLab(?=/Muse-Glimmer-Mac@[a-f0-9]{40}/docs/images/)'
             r'|(?<=https://cdn\[\.\]jsdelivr\[\.\]net/gh/)[L]iuyiLab(?=/Muse-Glimmer-Mac@)'
             r'|(?m:^Copyright \(c\) 2026 [L]iuyiLab$)')
    low = re.sub(owner, '<public-owner>', s).casefold()
    if any(w in low for w in words):
        fail(label,'local denylist')
    for name, pat in rules.items():
        content = re.sub(r'(?m)^(?:tree|parent|commit|object) [0-9a-f]{40,64}$','',s)
        if name=='contact':
            # Model file lengths and disk-space test fixtures are byte counts.
            content = re.sub(r'(?:(?:free|remaining):|missing==|\.gguf",\s*)\d{11}\b','',content)
        if re.search(pat,content,re.I):
            fail(label,name)
    for address in mail.findall(s):
        if address.lower() not in allowed and not address.endswith('@users.noreply.github.com'):
            fail(label,'email')

def approve(data,label):
    if hashlib.sha256(data).hexdigest() not in reviewed:
        fail(label,'unreviewed attachment')

def scan(name,data,label,package=False):
    global count
    count += 1
    path = Path(name)
    text(name,label)
    ext = path.suffix.lower()
    if ext in blocked or any(p.lower() in ('chats','knowledgebase','.ds_store','.privacy-local','credentials.json','id_rsa') or p.startswith('.env') for p in path.parts):
        fail(label,'private file')
    if name == "privacy-reviewed.sha256":
        # Only the exact digest manifest uses this grammar. A checksum may
        # contain a phone-shaped sequence of digits by chance.
        digests = [line for line in data.splitlines() if line]
        if not digests or not all(re.fullmatch(rb"[a-f0-9]{64}", line) for line in digests):
            fail(label,'invalid media digest list')
        return
    if ext in media:
        approve(data,label)
        if ext=='.xlsx':
            with zipfile.ZipFile(io.BytesIO(data)) as z:
                for el in ElementTree.fromstring(z.read('docProps/core.xml')):
                    if el.tag.endswith(('creator','lastModifiedBy')) and el.text not in ('Contributors',None):
                        fail(label,'author metadata')
    elif package and (path.name in ('MuseGlimmer','glimmer-office') or ext=='.exe'):
        lower = package_lower(data)
        for needle in words + ['/Users/', '\\Users\\', '/home/']:
            for enc in ('utf8','utf-16le'):
                if needle.encode(enc).lower() in lower:
                    fail(label,'binary identity')
        if re.search(rb'(?:sk-|ghp_|github_pat_)[A-Za-z0-9_-]{24,}',data):
            fail(label,'binary credential')
    elif b'\0' in data:
        fail(label,'unknown binary')
    else:
        text(data.decode('utf-8-sig'),label)

def git(*args):
    return subprocess.check_output(['git','-c','core.quotePath=false',*args])

def history(refs):
    objects = git('rev-list','--objects',*(refs or ['--all'])).splitlines()
    query = b''.join(row.split(b' ',1)[0]+b'\n' for row in objects)
    result = io.BytesIO(subprocess.check_output(['git','cat-file','--batch'],input=query))
    for row in objects:
        key, kind, size = result.readline().split()
        name = row.partition(b' ')[2].decode()
        data = result.read(int(size))
        assert result.read(1)==b'\n'
        label = key[:10].decode()
        if kind in (b'commit',b'tag'):
            text(public_commit_metadata(data.decode()),label)
        if kind==b'blob':
            scan(name,data,label)
        if kind==b'tree':
            while data:
                entry, tail = data.split(b'\0',1)
                text(entry.split(b' ',1)[1].decode(),label)
                data = tail[len(key)//2:]

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--history',action='store_true')
    parser.add_argument('--package',type=Path)
    parser.add_argument('refs',nargs='*')
    args = parser.parse_args()
    if args.history:
        history(args.refs)
    elif args.package:
        root = args.package
        if not root.is_dir():
            raise SystemExit('Missing staging directory')
        for f in root.rglob('*'):
            name = str(f.relative_to(root))
            if f.is_symlink():
                if name!='Applications' or os.readlink(f)!='/Applications':
                    fail('stage','unexpected symlink')
            elif f.is_file():
                scan(name,f.read_bytes(),'stage '+str(count+1),True)
    else:
        for name in git('ls-files','-z').decode().split('\0'):
            if name:
                scan(name,Path(name).read_bytes(),'tracked '+str(count+1))
        text(public_commit_metadata(git('log','-1','--format=raw').decode()),'HEAD')
    for label,reason in sorted(failures):
        print('BLOCK',label,reason,file=sys.stderr)
    print('Privacy checks:',count,'files,',len(failures),'findings')
    return int(bool(failures) or not count)

if __name__=='__main__':
    sys.exit(main())
