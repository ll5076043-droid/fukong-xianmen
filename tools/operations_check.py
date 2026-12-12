"""2c parity suite: actual v6.9.6 handlers, UI choices and simTick vs Godot.
Browser-only hook exposes cleanup (no rule changes); source on disk is untouched.
Each operation AND each simulated second is compared, first mismatch exits nonzero.
"""
import json,sys,math,copy,threading,http.server,functools,subprocess
from pathlib import Path
from playwright.sync_api import sync_playwright
ROOT=Path(__file__).resolve().parents[1]
APP=next(Path.home().glob('handoff-v6.9.6/*/03-源码/fukong-app'))
DATA=json.loads((ROOT/'data/sect_data.json').read_text()); B=DATA['B']; tiles={(int(t[0]),int(t[1])):int(t[2]) for t in DATA['tiles']}
cases=[]
def fixture(level=5,n=4):
 return dict(v=4,level=level,rep=3000,day=5,t=.3,nextId=1,res=dict(stone=20000,wood=10000,pill=500,herb=2000,qi=5000),owned=[True]*5,buildings=[],disciples=[dict(seed=.125+i*.173,realm=i%3,xp=5,rank=2,peak=-1,secl=0) for i in range(n)],stats=dict(built=0,**{'break':0},fail=0,orb=0,exp=0),sc={},evT=9999,wx='clear',wxT=1000)
def building(s,kind,lvl=1,island=0):
 occ=set()
 for b in s['buildings']:
  for dx in range(B[b['type']]['s']):
   for dz in range(B[b['type']]['s']):occ.add((b['x']+dx,b['z']+dz))
 size=B[kind]['s']
 for p,isl in tiles.items():
  cells={(p[0]+dx,p[1]+dz) for dx in range(size) for dz in range(size)}
  if isl==island and all(tiles.get(q)==isl for q in cells) and not cells&occ:
   s['buildings'].append(dict(type=kind,x=p[0],z=p[1],lvl=lvl,rot=0));return len(s['buildings'])
 raise AssertionError('no space')
def add(name,s,ops,seed=7,runtime=None):
 cases.append(dict(name=name,save=s,ops=ops,seed=seed,runtime=runtime or {}))
s=fixture();s['disciples'][0]['rank']=1;s['owned'][4]=False
add('lords_guards_replacement_resign',s,[['lord',0,0],['lord',1,1],['lord',2,1],['lord',2,-1],['lord',3,4],['lord',1,0],['tick',8]])
for kind in B:
 s=fixture();pos=next(p for p,i in tiles.items() if i==0 and all(tiles.get((p[0]+dx,p[1]+dz))==0 for dx in range(B[kind]['s']) for dz in range(B[kind]['s'])))
 add('build_'+kind,s,[['place',kind,*pos,3],['place',kind,*pos],['upgrade',1],['demo',1],['place',kind,*pos],['tick',3]])
s=fixture(level=1);p=next(p for p,i in tiles.items() if i==0);other=next(p for p,i in tiles.items() if i==1)
s['owned'][1]=False
add('build_guards',s,[['place','alchemy',*p],['place','field',*other],['place','field',999,999],['set','res',dict(stone=0,wood=0,pill=0,qi=0,herb=0)],['place','field',*p]])
s=fixture();building(s,'hall');p=next(p for p,i in tiles.items() if i==0 and all(tiles.get((p[0]+dx,p[1]+dz))==0 for dx in range(2) for dz in range(2)) and abs(p[0]-s['buildings'][0]['x'])>3)
add('unique_guard',s,[['place','hall',*p],['demo',1]])
s=fixture();building(s,'field',5);add('upgrade_max_and_missing',s,[['upgrade',1],['upgrade',999],['demo',999]])
s=fixture();building(s,'dorm');s['res']['stone']=0;add('upgrade_insufficient',s,[['upgrade',1]])
s=fixture(level=1);s['rep']=0;add('sect_levels',s,[['level'],['set','rep',3000],['level'],['level'],['level'],['level'],['level'],['tick',5]])
s=fixture(level=2);s['res']['stone']=0;add('sect_no_resources',s,[['level']])
for seed in [7,2024,99991,1,2,3,4,5,6,8,9,10]:
 s=fixture();building(s,'mystic');s['wx']='mist' if seed%2 else 'clear'
 # End-of-expedition injury must happen before worker assignment/closed-door decrement.
 for d in s['disciples']:d['realm']=2;d['xp']=23
 add('exploration_'+str(seed),s,[['explore',[0,1,2]],['explore',[3]],['demo',1],['tick',60],['tick',25],['demo',1]],seed)
s=fixture();s['disciples'][0]['secl']=20
add('exploration_selection',s,[['explore',[]],['explore',[0]],['explore',[1]],['tick',10],['tick',50]],2024)
# Loading a save with an expedition already in flight is a distinct path.
s=fixture();s['exp']=dict(t=1,ds=[dict(seed=s['disciples'][0]['seed'],name='李松',realm=0)])
add('exploration_loaded',s,[['tick',2]],7)
for seed in [7,2024,99991]:
 s=fixture(n=6);building(s,'arena');building(s,'train');s['disciples'][0]['rank']=0;s['disciples'][5]['realm']=5
 add('competition_'+str(seed),s,[['big'],['big'],['tick',180],['big'],['tick',5]],seed)
s=fixture(n=1);building(s,'arena');add('competition_too_few',s,[['big']])
s=fixture();building(s,'arena');add('competition_away',s,[['explore',[0,1,2]],['big'],['tick',60],['big']],2024)
for level in [1,3,5]:
 for ml in [1,3]:
  for day in [1,37]:
   s=fixture(level=level);s['day']=day;building(s,'merit',ml)
   add('comm_L%d_M%d_D%d'%(level,ml,day),s,[['comm'],['comm'],['deliver',0],['deliver',0],['deliver',1],['deliver',2],['deliver',3],['set','day',day+2],['comm'],['set','day',day+3],['comm'],['tick',3]])
s=fixture();add('comm_no_building',s,[['comm'],['deliver',0]])
s=fixture();building(s,'merit');s['res']={k:0 for k in s['res']};add('comm_insufficient',s,[['comm'],['deliver',0],['deliver',1],['deliver',2]])
# Mixed operation/continuous simulation path, sharing a single deterministic RNG stream.
s=fixture(n=3);building(s,'arena');building(s,'merit',3);building(s,'mystic');building(s,'train');building(s,'chuangong');building(s,'cave');s['disciples'][0]['rank']=0
add('mixed_actions_ticks',s,[['recruit'],['promote',0],['lord',1,0],['comm'],['deliver',0],['big'],['explore',[0,1]],['tick',65],['upgrade',4],['tick',135],['big'],['comm'],['tick',5]],99991)
(ROOT/'build/operations_cases.json').write_text(json.dumps(cases,ensure_ascii=False))
RUN=r'''c=>{
const G=window.__game,SC=window.__SC,XF=window.__XF;
window.__c2clear();SC._t.applyData(JSON.parse(JSON.stringify(c.save)));const S=G.S;
c.save.buildings.forEach((b,i)=>S.buildings[i].lvl=b.lvl);
Object.assign(S,JSON.parse(JSON.stringify(c.runtime)));G.setSpeed(0);XF.tide={on:0,t:0,next:150,k:0};XF.tideMul=1;
for(const k of Object.keys(XF))if(typeof XF[k]==='function'&&k!=='sim')XF[k]=function(){};
let a=c.seed,rn=0;const R=Math.random;
function rnd(){a|=0;a=a+0x6D2B79F5|0;let t=Math.imul(a^a>>>15,1|a);t=t+Math.imul(t^t>>>7,61|t)^t;rn++;return((t^t>>>14)>>>0)/4294967296}
let recruitUsed=false,mode='';
Math.random=function(){const st=new Error().stack;if(st.includes('three.min.js')||st.includes('pickFreeTile'))return R();if(mode==='recruit'){if(recruitUsed)return R();recruitUsed=true}return rnd()};
const snaps=[];
const clean=()=>JSON.parse(JSON.stringify({level:S.level,res:S.res,rep:S.rep,buildings:S.buildings.map(b=>({id:b.id,type:b.type,x:b.x,z:b.z,lvl:b.lvl,rot:b.rot||0})),nextId:S.nextId,stats:S.stats,sc:S.sc,exp:S.exp||null,ds:S.disciples.map(d=>[d.seed,d.rank|0,d.peak==null?-1:d.peak,d.realm,d.xp,d.secl,!!d.away,d.job,d.isl,d.nb||0]),rn,day:S.day,t:S.t,tick:S.tickN,wx:S.wx,wxT:S.wxT,ach:S.ach,evT:S.evT,charge:S.edict.charge}));
function rowD(i){const row=document.createElement('div');if(S.disciples[i])SC.dButtons(S.disciples[i],row);return row}
function lord(i,island){const d=S.disciples[i];if(!d)return;const b=Array.from(rowD(i).children).find(b=>b.textContent.includes('峰主'));if(!b)return;if(island===-1){if(d.peak>=0)b.onclick();return}if(d.peak>=0)b.onclick();b.onclick();const def=G.ISLANDS[island];if(!def)return;const choice=Array.from(document.querySelectorAll('#mrow button')).find(b=>b.textContent.startsWith(def.name+' ·'));if(choice)choice.click()}
try{for(const op of c.ops){mode=op[0];recruitUsed=false;
 switch(mode){
 case 'lord':lord(op[1],op[2]);break;
 case 'place':G.place(op[1],op[2],op[3],false,op[4]||0);break;
 case 'demo':{const b=S.buildings.find(b=>b.id===op[1]);if(b)G.demolish(b);break}
 case 'upgrade':{const b=S.buildings.find(b=>b.id===op[1]);if(b)G.upgrade(b);break}
 case 'level':G.levelUp();break;
 case 'explore':{G.expUI(true);const go=document.querySelector('#mrow .btn.primary');if(!go||!go.textContent.includes('出发'))break;for(const i of op[1]){const b=document.querySelector('#mbox .exd[data-i="'+i+'"]');if(b)b.click()}go.click();break}
 case 'big':{const arena=S.buildings.find(b=>b.type==='arena');if(arena){const row=document.createElement('div');SC.bButtons(arena,row);row.firstChild.onclick()}break}
 case 'comm':SC.commUI();break;
 case 'deliver':{const box=document.querySelector('#cml');if(box){const bs=box.querySelectorAll('button');if(bs[op[1]])bs[op[1]].onclick()}break}
 case 'recruit':document.getElementById('bRecruit').onclick();break;
 case 'promote':{const b=Array.from(rowD(op[1]).children).find(b=>b.textContent.includes('晋升'));if(b)b.onclick();break}
 case 'set':S[op[1]]=JSON.parse(JSON.stringify(op[2]));break;
 case 'tick':for(let i=0;i<op[1];i++){S.t+=1/90;if(S.t>=1){S.t-=1;S.day++}G.sim();snaps.push(clean());const m=document.getElementById('modal');if(m)m.style.display='none'}break;
 }
 if(mode!=='tick')snaps.push(clean());
 }}finally{Math.random=R}
return {name:c.name,snaps}
}'''
class Quiet(http.server.SimpleHTTPRequestHandler):
 def log_message(self,*a):pass
srv=http.server.ThreadingHTTPServer(('127.0.0.1',0),functools.partial(Quiet,directory=str(APP/'web')));threading.Thread(target=srv.serve_forever,daemon=True).start()
try:
 with sync_playwright() as p:
  browser=p.chromium.launch(args=['--use-gl=swiftshader','--enable-unsafe-swiftshader']);pg=browser.new_page()
  original=(APP/'web/js/game.js').read_text().replace('var axC=null;', 'var axC=null;C._resetAxis=function(){axC=null};')
  hook="window.__c2clear=function(){S.buildings.slice().forEach(removeBuildingMesh);S.disciples.forEach(function(d){if(d.mesh&&d.mesh.parent)d.mesh.parent.remove(d.mesh)});while(orbs.length)removeOrb(0);tiles.forEach(function(t){t.b=null});SC._resetAxis();selId=null;selD=null;document.getElementById('mbox').innerHTML='';};\n"
  assert original.count('window.__game={')==1
  pg.route('**/js/game.js',lambda route:route.fulfill(status=200,content_type='application/javascript',body=original.replace('window.__game={',hook+'window.__game={')))
  pg.goto('http://127.0.0.1:%d/index.html'%srv.server_port);pg.wait_for_function('window.__ready',timeout=120000);pg.evaluate('window.__game.setSpeed(0)');pg.wait_for_timeout(300)
  js=[]
  for c in cases:
   print('JS_START',c['name'],flush=True);js.append(pg.evaluate(RUN,c))
  browser.close()
finally:srv.shutdown();srv.server_close()
(ROOT/'build/operations_js.json').write_text(json.dumps(js,ensure_ascii=False))
result=subprocess.run([str(Path.home()/'godot/godot'),'--headless','--path',str(ROOT),'--script','res://tests/operations_gd.gd','--',str(ROOT/'build/operations_cases.json'),str(ROOT/'build/operations_gd.json')],timeout=100)
if result.returncode:sys.exit(result.returncode)
gd=json.loads((ROOT/'build/operations_gd.json').read_text())
def compare(a,b,path=''):
 if isinstance(a,(int,float)) and not isinstance(a,bool) and isinstance(b,(int,float)) and not isinstance(b,bool):
  assert math.isclose(a,b,rel_tol=1e-9,abs_tol=1e-7),(path,a,b)
 elif isinstance(a,dict):
  assert isinstance(b,dict) and a.keys()==b.keys(),(path,list(a),list(b) if isinstance(b,dict) else b)
  for k in a:compare(a[k],b[k],path+'/'+k)
 elif isinstance(a,list):
  assert isinstance(b,list) and len(a)==len(b),(path,len(a),len(b))
  for i,(x,y) in enumerate(zip(a,b)):compare(x,y,path+'/'+str(i))
 else:assert a==b,(path,a,b)
assert len(js)==len(gd)==len(cases)
for a,b in zip(js,gd):compare(a,b,a['name']);print('PASS',a['name'],len(a['snaps']),flush=True)
print('OPERATIONS_ALL_PASS',len(cases),'cases',sum(len(a['snaps']) for a in js),'snapshots',flush=True)
