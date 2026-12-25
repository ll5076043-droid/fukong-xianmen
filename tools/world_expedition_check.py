from pathlib import Path
import subprocess,json,math
root=Path(__file__).resolve().parents[1]
source=next(Path.home().glob('handoff-v6.9.6/*/03-源码/fukong-app/web/js/world-core.js'))
subprocess.run(['node','tools/world_expedition_oracle.cjs',str(source),str(root/'build')],cwd=root,check=True,timeout=20)
p=subprocess.run(['timeout','90',str(Path.home()/'godot/godot'),'--headless','--path',str(root),'--script','res://tests/world_expedition_test.gd','--',str(root/'build/world_expedition_cases.json'),str(root/'build/world_expedition_gd.json')],cwd=root,capture_output=True,text=True,timeout=100)
print(p.stdout,p.stderr,flush=True)
assert p.returncode==0 and 'WORLD_EXPEDITION_DONE' in p.stdout and 'SCRIPT ERROR' not in p.stderr and 'ERROR:' not in p.stderr
js=json.loads((root/'build/world_expedition_js.json').read_text());gd=json.loads((root/'build/world_expedition_gd.json').read_text())
def compare(a,b,path):
 if isinstance(a,(int,float)) and not isinstance(a,bool) and isinstance(b,(int,float)) and not isinstance(b,bool):assert math.isclose(a,b,rel_tol=1e-9,abs_tol=1e-7),(path,a,b)
 elif isinstance(a,dict):
  assert isinstance(b,dict) and a.keys()==b.keys(),(path,a.keys(),b.keys() if isinstance(b,dict) else b)
  for k in a:compare(a[k],b[k],path+'/'+k)
 elif isinstance(a,list):
  assert isinstance(b,list) and len(a)==len(b),(path,len(a),len(b))
  for i,(x,y) in enumerate(zip(a,b)):compare(x,y,path+'/'+str(i))
 else:assert type(a)==type(b) and a==b,(path,a,b)
assert len(js)==len(gd)
for a,b in zip(js,gd):compare(a,b,a['name']);print('PASS',a['name'])
print('WORLD_EXPEDITION_ALL_PASS',len(js),'scenarios',sum(len(c['snaps']) for c in js),'snapshots')
