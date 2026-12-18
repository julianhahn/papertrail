import sys,json,re,os,uuid,math,shutil,subprocess,time
from pathlib import Path
ROOT=Path(__file__).resolve().parent
sys.path.insert(0,str(ROOT/'tools/lib'))
from PIL import Image,ImageFont,ImageDraw
from pygments import lex
from pygments.lexers import get_lexer_by_name
from pygments.token import Token as T
import fastjsonschema
P=ROOT/'projects'
def obj(**kw):return dict(type='object',properties=kw,required=list(kw),additionalProperties=False)
def string(n):return dict(type='string',minLength=1,maxLength=n)
def arr(item,n,lo=1):return dict(type='array',items=item,minItems=lo,maxItems=n)
ident=dict(type='string',pattern='^[a-z][a-z0-9-]{0,47}$')
num=dict(type='integer',minimum=1,maximum=10000000)
excerpt=obj(id=ident,file=string(300),language=string(25),start=num,lines=arr(dict(type='string',maxLength=220),36))
page=obj(id=ident,title=string(52),column=dict(type='integer',minimum=1,maximum=3),excerpts=arr(excerpt,8))
anchor=obj(excerpt=ident,line=num)
link=obj(source=anchor,target=anchor)
page['properties']['note']=string(150)
schema=obj(title=string(68),revision=string(64),pages=arr(page,18),calls=arr(link,32,0))
import boards
env=obj(id=ident,title=string(50),kind=dict(enum=boards.KINDS),host=string(74),entry=string(85),column=dict(type='integer',minimum=1,maximum=3))
env['properties']['column']['minimum']=0
sticky=obj(author=string(50),summary=string(200),url=dict(type='string',pattern=r'^https://github[.]com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/pull/[0-9]+#(discussion_r|issuecomment-|pullrequestreview-)[0-9]+$'))
sticky['properties']['anchor']=anchor
page['properties']['comments']=arr(sticky,20,0)
page['properties']['phase']=dict(enum=['before','after'])
excerpt['properties']['highlight']=arr(num,36)
schema['properties']['environments']=arr(env,6)
page['properties']['environment']=ident
link['properties'].update(kind=dict(enum=list(boards.LINKS)),label=string(30))
schema['properties']['pull_url']=dict(type='string',pattern=r'^https://github[.]com/[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+/pull/[0-9]+$')
schema['properties']['stack_id']=ident
schema['properties']['trace']=arr(ident,18,0)
schema['$schema']='http://json-schema.org/draft-07/schema#'
def check(d):
 fastjsonschema.compile(schema)(d)
 trace=d.get('trace',[])
 if len(set(trace))!=len(trace) or set(trace)-{p['id'] for p in d['pages']}:raise ValueError('Trace requires unique existing page IDs')
 envs={b['id']:b for b in d.get('environments',[])}
 if len(envs)!=len(d.get('environments',[])):raise ValueError('Duplicate environment')
 if any(sum(b['column']==i for b in envs.values())>2 for i in range(1,4)):raise ValueError('Use at most two boards per column')
 for b in envs.values():
  if (b['kind']=='comparison')!=(b['column']==0):raise ValueError('Column zero is for comparisons')
 owners={}
 ids=set(); refs={}; edges=set()
 for p in d['pages']:
  if (envs or 'environment' in p) and p.get('environment') not in envs:raise ValueError('Missing runtime for '+p['id'])
  for x in [p]+p['excerpts']:
   if x['id'] in ids:raise ValueError('Duplicate ID '+x['id'])
   ids.add(x['id'])
  for e in p['excerpts']:
   if any(i not in range(e['start'],e['start']+len(e['lines'])) for i in e.get('highlight',[])):raise ValueError('Highlight outside excerpt')
   owners[e['id']]=p.get('environment')
   get_lexer_by_name(e['language'])
   for i,line in enumerate(e['lines'],e['start']):
    refs[e['id'],i]=line.strip()
 for p in d['pages']:
  for note in p.get('comments',[]):
   a=note.get('anchor')
   if a and (not refs.get((a['excerpt'],a['line'])) or not any(e['id']==a['excerpt'] for e in p['excerpts'])):
    raise ValueError('Comment outside its page: '+note['url'])
 for c in d['calls']:
  pair=tuple((c[k]['excerpt'],c[k]['line']) for k in ['source','target'])
  if pair in edges or pair[0]==pair[1] or not all(refs.get(x) for x in pair):raise ValueError('Duplicate, self or missing connection '+str(pair))
  if c.get('kind','call')=='call' and owners[pair[0][0]]!=owners[pair[1][0]]:raise ValueError('A cross-runtime link needs a transport kind')
  if c.get('kind','call')!='call' and not c.get('label'):raise ValueError('Describe the connection mechanism')
  edges.add(pair)
def font(name,size):return ImageFont.truetype(str(Path(os.environ['WINDIR'])/'Fonts'/(name+'.ttf')),size)
def color(token):
 for typ,hex in [(T.Keyword,'#80359c'),(T.Literal.String,'#006048'),(T.Comment,'#64776b'),(T.Name.Builtin,'#1d4ea0'),(T.Name.Function,'#1658ac'),(T.Literal.Number,'#aa351d'),(T.Operator,'#7f345e')]:
  if token in typ:return hex
 return '#152739'
def sheet(p,index,w,h,path,ppu=0):
 W=round(w*(ppu or 300));H=round(h*300) if not ppu else 500
 img=Image.new('RGB',(W,H),'#fff8e9');draw=ImageDraw.Draw(img)
 hue=['#135a80','#883c51','#19685b','#754492','#875412'][index%5]
 hue={'before':'#a83f32','after':'#117254'}.get(p.get('phase'),hue)
 draw.rectangle((0,0,W,16),fill=hue)
 def text(x,y,t,face,size,c,maxw):
  f=font(face,size)
  if f.getlength(t)>maxw:f=font(face,max(10,int(size*maxw/f.getlength(t))))
  draw.text((x,y),t,font=f,fill=c,anchor='lt')
 text(64,39,({'before':'VORHER','after':'NACHHER'}.get(p.get('phase'),'%02d'%(index+1)))+'   /   '+p['title'],'arialbd',42,hue,W-128)
 header=111
 if p.get('note'):
  import textwrap
  for line in textwrap.wrap(p['note'],width=int((W-140)/19)):
   text(67,header,line,'arial',32,'#333b44',W-132)
   header+=45
  header+=12
 def layout(size,paint=False):
  f=font('consolab',size);cw=f.getlength('M');cap=int((W-254)/cw);yy=header; anchors={}
  def notes(y,where):
   import textwrap
   for idx,n in enumerate(p.get('comments',[])):
    if n.get('anchor')!=where:continue
    left=170 if where else 70
    right=W-76
    rows=textwrap.wrap(n['summary'],max(12,int((right-left-90)/21)))
    top=y+19
    bottom=top+85+len(rows)*48
    if paint:
     anchors['@note'+str(idx)]=(top+bottom)/2/H
     anchors['@size'+str(idx)]=(bottom-top)/H
     draw.rectangle((left+9,top+11,right+10,bottom+12),fill='#d5c8ad')
     draw.rectangle((left,top,right,bottom),fill='#ffeb89')
     draw.rectangle((left,top,right,top+55),fill='#ffdc61')
     draw.polygon([(right-39,bottom),(right,bottom-39),(right,bottom)],fill='#dda842')
     tag='L'+str(where['line']) if where else 'PR'
     text(left+25,top+11,tag+'   /   '+n['author']+'   /   Summary','consolab',32,'#734416',right-left-250)
     text(right-172,top+11,'GitHub >','consolab',30,'#32466a',155)
     for j,row in enumerate(rows):text(left+24,top+69+j*48,row,'segoeprb',34,'#382e20',right-left-72)
    y=bottom+25
   return y
  yy=notes(yy,None)
  for e in p['excerpts']:
   if paint:
    draw.line((55,yy,W-55,yy),fill='#b9b8ad',width=2)
    text(70,yy+13,e['file']+'    /    L'+str(e['start']),'consolab',min(32,size+4),'#58616a',W-140)
   yy+=62
   lexer=get_lexer_by_name(e['language'],stripnl=False,ensurenl=False)
   for no,line in enumerate(e['lines'],e['start']):
    raw=line.expandtabs(4)
    if paint:
     anchors[e['id']+':'+str(no)]=(yy+size*.55)/H
     draw.text((142,yy),str(no),font=font('consola',int(size*.82)),fill='#797e82',anchor='ra')
    cuts=[0]
    while len(raw)-cuts[-1]>cap:
     a=cuts[-1];end=a+cap
     cut=max([a+match.end() for match in re.finditer(r'[, (]',raw[a:end]) if match.end()>cap*.33] or [end])
     cuts.append(cut)
    chars=[]
    if paint:
     if no in e.get('highlight',[]):
      draw.rectangle((157,yy-2,W-34,yy+len(cuts)*size*1.27-2),fill='#ffdcd2' if p.get('phase')=='before' else '#d2f3df')
     for kind,t in lex(raw,lexer):
      chars.extend((ch,color(kind)) for ch in t)
     for match in re.finditer(r'[A-Za-z_$][\w$]*(?=\s*\()',raw):
      for i in range(*match.span()):
       if i<len(chars) and chars[i][1]=='#152739':chars[i]=(chars[i][0],'#095eab')
     row=0
     for j,(ch,c) in enumerate(chars):
      if row+1<len(cuts) and j==cuts[row+1]:row+=1
      if not ch.isspace():draw.text((171+(j-cuts[row])*cw,yy+row*size*1.27),ch,font=f,fill=c)
    yy+=len(cuts)*size*1.27
    yy=notes(yy,dict(excerpt=e["id"],line=no))
   yy+=21
  return yy,anchors
 if ppu:
  H=math.ceil(layout(32)[0]+25)
  if path is None:return {},H/ppu
  canvas=Image.new('RGB',(W,H),'#fff8e9')
  canvas.paste(img,(0,0))
  draw=ImageDraw.Draw(canvas)
  anchors=layout(32,True)[1]
  canvas.save(path,compress_level=2)
  return anchors,H/ppu
 for sz in range(46,19,-1):
  if layout(sz)[0]<=H-9:break
 else:raise ValueError('Too much code on '+p['id']+'. Split the page or use fewer excerpts.')
 anchors=layout(sz,True)[1];img.save(path,compress_level=2)
 return anchors
def slug(s):
 if not re.fullmatch('[a-z][a-z0-9-]{0,47}',s) or re.fullmatch('con|prn|aux|nul|com[0-9]|lpt[0-9]',s):raise ValueError('Invalid project id')
 return s
def read(path):return json.loads(Path(path).read_text(encoding='utf-8-sig'))
def save(path,data):
 tmp=path.with_suffix('.tmp');tmp.write_text(json.dumps(data,indent=2,ensure_ascii=False),encoding='utf8');os.replace(tmp,path)
def build(name,d,on_page=None):
 check(d);folder=P/slug(name);folder.mkdir(parents=True,exist_ok=True)
 rev=uuid.uuid4().hex;work=folder/rev;work.mkdir()
 try:
  plates=[]
  if d.get('environments'):
   # A card needs its final desk coordinates before it can leave the folder.
   pending={}
   def measure(page,index,w,h,path,ppu):
    pending[page['id']]=(page,index,w,h,path,ppu)
    return sheet(page,index,w,h,None,ppu)
   pages,plates=boards.layout(d,work,measure if on_page else sheet)
   for i,card in enumerate(pages):
    if on_page:
     card['anchors'],_=sheet(*pending[card['id']])
     on_page(rev,plates,pages[:i+1],len(pages))
  else:
   cols=sorted(set(p['column'] for p in d['pages']));stride=11.15/len(cols);w=min(7.6,stride-.73)
   pages=[]
   for i,p in enumerate(d['pages']):
    col=[q for q in d['pages'] if q['column']==p['column']]
    weights=[5+sum(len(e['lines'])+2 for e in q['excerpts']) for q in col]
    ix=col.index(p);unit=(7.1-.27*(len(col)-1))/sum(weights)
    h=weights[ix]*unit;z=-3.55+sum(weights[:ix])*unit+.27*ix+h/2
    x=(cols.index(p['column'])-(len(cols)-1)/2)*stride
    anchors=sheet(p,i,w,h,work/(p['id']+'.png'))
    pages.append(dict(id=p['id'],title=p['title'],x=x,z=z,w=w,h=h,anchors=anchors))
    if on_page:on_page(rev,plates,pages,len(d['pages']))
  from folders import cover
  cover(name,d,work/'cover.jpg')
  save(work/'overview.json',d)
  by_id={p['id']:p for p in d['pages']}
  for card in pages:
   card['links']=[n['url'] for n in by_id[card['id']].get('comments',[])]
  scene=dict(trace=d.get('trace',[]),title=d['title'],revision=d['revision'],version=rev,pages=pages,boards=plates,calls=d['calls'])
  for key in ('pull_url','stack_id'):
   if key in d:scene[key]=d[key]
  save(folder/'overview.json',d);save(folder/'scene.json',scene)
 except:
  shutil.rmtree(work);raise
 for old in sorted([a for a in folder.iterdir() if a.is_dir() and re.fullmatch('[0-9a-f]{32}',a.name) and (a/'overview.json').is_file()],key=lambda a:a.stat().st_mtime,reverse=True)[2:]:
  if not old.is_symlink() and not old.is_junction():shutil.rmtree(old)
 print('Built',name,rev)
def show(name):
 folder=P/slug(name)
 if not (folder/'scene.json').exists():raise ValueError('Unknown project '+name)
 token=uuid.uuid4().hex
 save(ROOT/'open.json',dict(id=name,nonce=token))
 if not (ROOT/'alive').exists() or time.time()-(ROOT/'alive').stat().st_mtime>3:
  subprocess.Popen([str(ROOT/'Papertrail.exe'),'--','--requested'],cwd=ROOT)
 for _ in range(120):
  try:
   state=read(ROOT/'active.json')
   if state.get('nonce')==token and state.get('project')==name and state.get('version')==read(folder/'scene.json')['version']:
    print('Open',state);return
  except (ValueError,OSError):pass
  time.sleep(.1)
 raise RuntimeError('No viewer acknowledgement within 12s')
def main(cmd='help',name='',*args):
 if cmd=='list':
  for path in P.glob('*/overview.json'):print(path.parent.name,read(path)['title'])
  return
 if cmd=='schema':save(ROOT/'overview.schema.json',schema);return
 if cmd=='check':check(read(name));print('Valid');return
 if cmd=='open':show(name);return
 if cmd not in ('apply','rebuild','pages','put-page','drop-page','move-page','assign','boards','links'):
  print('desk.py list | check FILE | apply ID FILE | open ID | rebuild ID | pages ID | put-page ID FILE | drop-page ID PAGE | move-page ID PAGE COLUMN INDEX | assign ID PAGE ENV COLUMN | boards ID | links ID FILE');return
 path=P/slug(name)/'overview.json'
 d=read(args[0]) if cmd=='apply' else read(path)
 if cmd=='boards':
  for b in d.get('environments',[]):print(b['id'],b['title'],b['host'],b['entry'])
  return
 if cmd=='assign':
  q=next(p for p in d['pages'] if p['id']==args[0])
  q.update(environment=args[1],column=int(args[2]))
 if cmd=='pages':
  for p in d['pages']:print(p.get('environment','-'),p['column'],p['id'],p['title'],[e['id'] for e in p['excerpts']])
  return
 if cmd=='links':d['calls']=read(args[0])
 if cmd=='put-page':
  p=read(args[0]);j=next((i for i,q in enumerate(d['pages']) if q['id']==p['id']),len(d['pages']))
  d['pages'][j:j+1]=[p]
 if cmd in ('drop-page','move-page'):
  p=next(q for q in d['pages'] if q['id']==args[0]);d['pages'].remove(p)
  if cmd=='drop-page':
   if p['id'] in d.get('trace',[]):d['trace'].remove(p['id'])
   removed={e['id'] for e in p['excerpts']}
   d['calls']=[c for c in d['calls'] if all(a['excerpt'] not in removed for a in (c['source'],c['target']))]
  else:
   p['column']=int(args[1]);d['pages'].insert(int(args[2]),p)
 build(name,d)
 if '--no-open' not in args:show(name)
if __name__=='__main__':main(*sys.argv[1:])

