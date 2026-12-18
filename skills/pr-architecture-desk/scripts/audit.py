import json,sys,subprocess,textwrap
from pathlib import Path
from functools import lru_cache
repo,base,head,file,*old=sys.argv[1:]
def git(*args):
    return subprocess.check_output(['git','-C',repo,*args]).decode('utf8')
def read(path):
    return json.loads(Path(path).read_text(encoding='utf-8-sig'))
@lru_cache(None)
def source(rev,path):
    return git('show',rev+':'+path).splitlines()
def norm(lines):
    return textwrap.dedent('\n'.join(lines)).strip()
def coverage(d):
    result={('page',p['id']) for p in d['pages']}
    for p in d['pages']:
        for e in p['excerpts']:
            result.update((p['id'],e['id'],e['file'],e['start']+i) for i in range(len(e['lines'])))
    result.update(('edge',json.dumps(c,sort_keys=True)) for c in d['calls'])
    return result
d=read(file)
errors=[]
boards={b['id']:b['kind'] for b in d['environments']}
pairs=[[],[]]
seen=set()
for p in d['pages']:
    if boards[p['environment']]=='comparison':
        i=p['column']-1
        if i not in (0,1) or p.get('phase')!=['before','after'][i]:
            sys.exit('Wrong comparison lane '+p['id'])
        pairs[i].append(p['title'])
    rev=base if p.get('phase')=='before' else head
    for e in p['excerpts']:
        seen.add(e['file'])
        start=e['start']-1
        if norm(source(rev,e['file'])[start:start+len(e['lines'])])!=norm(e['lines']):
            errors.append('Source mismatch '+e['id'])
if not pairs[0] or pairs[0]!=pairs[1]:errors.append('Unpaired comparisons')
if old:
    lost=coverage(read(old[0]))-coverage(d)
    if lost:errors.append('Lost coverage '+str(sorted(lost)[:10]))
print('Review files without excerpts:', *sorted(set(git('diff','--name-only',base,head).splitlines())-seen),sep='\n')
if errors:sys.exit('\n'.join(errors))
print('Verified',len(pairs[0]),'pairs and',len(d['pages']),'pages')
