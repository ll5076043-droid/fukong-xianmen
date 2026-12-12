"""2d.1 state parity gate, original JavaScript executed in Node VM."""
import json,math,subprocess
from pathlib import Path
root=Path(__file__).resolve().parents[1]
source=next(Path.home().glob('handoff-v6.9.6/*/03-源码/fukong-app/web/js/world-core.js'))
subprocess.run(['node','tools/world_state_oracle.cjs',str(source),str(root/'build')],cwd=root,check=True,timeout=20)
p=subprocess.run([str(Path.home()/'godot/godot'),'--headless','--path',str(root),'--script','res://tests/world_state_test.gd','--',str(root/'build/world_state_cases.json'),str(root/'build/world_state_gd.json')],cwd=root,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=40)
print(p.stdout,flush=True)
assert p.returncode==0 and 'RAW_UNCHANGED=true' in p.stdout and 'SCRIPT ERROR' not in p.stdout and 'ERROR:' not in p.stdout
js=json.loads((root/'build/world_state_js.json').read_text());gd=json.loads((root/'build/world_state_gd.json').read_text())
def same(a,b,p):
 if isinstance(a,(int,float)) and not isinstance(a,bool) and isinstance(b,(int,float)) and not isinstance(b,bool):assert math.isclose(a,b,rel_tol=1e-12,abs_tol=1e-12),(p,a,b)
 elif isinstance(a,dict):
  assert isinstance(b,dict) and a.keys()==b.keys(),(p,a.keys(),b.keys() if isinstance(b,dict) else b)
  for k in a:same(a[k],b[k],p+'/'+k)
 elif isinstance(a,list):
  assert isinstance(b,list) and len(a)==len(b),(p,len(a),b)
  for i,(x,y) in enumerate(zip(a,b)):same(x,y,p+'/'+str(i))
 else:assert type(a)==type(b) and a==b,(p,a,b)
assert len(js)==len(gd)
rejections=0
for a,b in zip(js,gd):
 if a.pop('throws'):rejections+=1;assert b['world'] is None,a['name'];print('PASS SAFE_REJECT',a['name'])
 same(a,b,a['name']);print('PASS',a['name'])
print('WORLD_STATE_ALL_PASS',len(js),'cases',rejections,'safe rejects')
