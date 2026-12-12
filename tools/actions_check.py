import json,sys,subprocess,functools,http.server,threading,math
from pathlib import Path
from playwright.sync_api import sync_playwright
root=Path(__file__).resolve().parents[1]
app=next(Path.home().glob('handoff-v6.9.6/*/03-源码/fukong-app'))
cases=[]
def add(name,rank=0,realm=0,buildings=(),stone=5000,pill=50,n=1,ops=None,level=3):
 ds=[dict(seed=.123+i*.17,realm=realm,xp=0,secl=0,rank=rank,peak=-1) for i in range(n)]
 bs=[dict(type=t,lvl=l,x=i*3,z=0) for i,(t,l) in enumerate(buildings)]
 cases.append(dict(name=name,seed=2024,state=dict(level=level,rep=0,res=dict(stone=stone,pill=pill,wood=0,herb=0,qi=0),disciples=ds,buildings=bs),ops=ops or [0]))
add('rank0_success');add('rank0_insufficient',stone=59)
add('rank1_realm_low',rank=1,buildings=[('chuangong',1)])
add('rank1_missing_hall',rank=1,realm=1)
add('rank1_success',rank=1,realm=1,buildings=[('chuangong',1)])
add('rank1_no_pills',rank=1,realm=1,buildings=[('chuangong',1)],pill=1)
add('rank2_realm_low',rank=2,realm=1,buildings=[('cave',1)])
add('rank2_no_cave',rank=2,realm=2)
add('rank2_success',rank=2,realm=2,buildings=[('cave',1)])
add('rank2_compete_one_seat',rank=2,realm=2,n=2,buildings=[('cave',1)],ops=[0,1,0])
add('rank3_no_change',rank=3,realm=3)
add('promotion_chain',realm=2,buildings=[('chuangong',1),('cave',1)],ops=[0,0,0,0])
add('exact_cost',stone=60,pill=0)
for seed in [7,2024,99991]:
 for gate in [False,True]:
  add('recruit_%s_%s'%(seed,gate),n=0,level=1,buildings=[('shanmen',1)] if gate else [],ops=['recruit']*8);cases[-1]['seed']=seed
add('recruit_no_money',stone=19,n=0,ops=['recruit'])
add('recruit_exact_money',stone=20,n=0,ops=['recruit','recruit'])
add('dorm_capacity',n=0,level=1,buildings=[('dorm',3)],ops=['recruit']*16)
add('multiple_dorms',n=0,level=5,buildings=[('dorm',1),('dorm',2)],ops=['recruit']*27)
# Fill derived fields exactly as SaveData does.
SUR='李王张刘陈杨赵黄周吴徐孙胡朱高林何郭马罗';GIV='清玄云鹤松竹梅兰一无子道若灵虚长青白紫明安然宁远舟溪山风月'
for c in cases:
 for d in c['state']['disciples']:
  s=math.floor(d['seed']*1000);d.update(name=SUR[s%len(SUR)]+GIV[(s*7+3)%len(GIV)]+(GIV[(s*13+5)%len(GIV)] if s%3 else ''),comp=math.floor(d['seed']*37)%31,bone=math.floor(d['seed']*53)%21)
(root/'build/actions_cases.json').write_text(json.dumps(cases,ensure_ascii=False))
class Quiet(http.server.SimpleHTTPRequestHandler):
 def log_message(self,*a): pass
srv=http.server.ThreadingHTTPServer(('127.0.0.1',0),functools.partial(Quiet,directory=str(app/'web')))
threading.Thread(target=srv.serve_forever,daemon=True).start()
RUN=r'''cases=>{
const G=window.__game,SC=window.__SC,out=[];
for(const c of cases){const S=G.S;
// Only recruitment price/capacity and promotion handlers are under test; fixture buildings need no meshes.
for(const d of S.disciples)if(d.mesh&&d.mesh.parent)d.mesh.parent.remove(d.mesh);
Object.assign(S,JSON.parse(JSON.stringify(c.state)));
const saved=S.disciples;S.disciples=[];for(const d of saved){const live=G.addDisciple(true);Object.assign(live,d);}
let a=c.seed;function rnd(){a|=0;a=a+0x6D2B79F5|0;let t=Math.imul(a^a>>>15,1|a);t=t+Math.imul(t^t>>>7,61|t)^t;return((t^t>>>14)>>>0)/4294967296}
const snaps=[];
for(const op of c.ops){
 const R=Math.random;let used=false;
 Math.random=function(){const st=new Error().stack;if(!used&&st.includes('addDisciple')&&!st.includes('three.min.js')){used=true;return rnd()}return R()};
 try{if(op==='recruit') document.getElementById('bRecruit').onclick();
 else {const row=document.createElement('div');SC.dButtons(S.disciples[op],row);const b=Array.from(row.children).find(x=>x.textContent.includes('晋升'));if(b)b.onclick();}}
 finally{Math.random=R}
 snaps.push({cap:G.capOf(),cost:Math.round((20+5*S.disciples.length)*SC.recruitMul()),res:{...S.res},rep:S.rep,ds:S.disciples.map(d=>[d.seed,d.rank|0,d.realm,d.name,d.comp,d.bone])});
}
out.push({name:c.name,snaps});
}return out}'''
try:
 with sync_playwright() as p:
  b=p.chromium.launch(args=['--use-gl=swiftshader','--enable-unsafe-swiftshader']);pg=b.new_page();pg.goto('http://127.0.0.1:%s/index.html'%srv.server_port);pg.wait_for_function('window.__ready',timeout=120000);pg.evaluate('window.__game.setSpeed(0)');pg.wait_for_timeout(300)
  js=pg.evaluate(RUN,cases);b.close()
finally:srv.shutdown();srv.server_close()
(root/'build/actions_js.json').write_text(json.dumps(js,ensure_ascii=False))
r=subprocess.run([str(Path.home()/'godot/godot'),'--headless','--path',str(root),'--script','res://tests/actions_gd.gd','--',str(root/'build/actions_cases.json'),str(root/'build/actions_gd.json')],timeout=50)
if r.returncode:sys.exit(r.returncode)
gd=json.loads((root/'build/actions_gd.json').read_text())
def compare(a,b,path=''):
 if isinstance(a,(int,float)) and isinstance(b,(int,float)):
  assert math.isclose(a,b,rel_tol=1e-9,abs_tol=1e-9),(path,a,b)
 elif isinstance(a,dict):
  assert a.keys()==b.keys(),path
  for k in a:compare(a[k],b[k],path+'/'+k)
 elif isinstance(a,list):
  assert len(a)==len(b),(path,len(a),len(b))
  for i,(x,y) in enumerate(zip(a,b)):compare(x,y,path+'/'+str(i))
 else:assert a==b,(path,a,b)
assert len(js)==len(gd)==len(cases)
for a,b in zip(js,gd):compare(a,b,a['name']);print('PASS',a['name'],len(a['snaps']))
print('ACTIONS_ALL_PASS',len(cases),'cases',sum(len(c['ops']) for c in cases),'operations')
