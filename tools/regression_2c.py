"""Serial regression gate; fail closed even where old shell scripts return 0 on mismatch."""
from pathlib import Path
import subprocess, re
root=Path(__file__).resolve().parents[1]
def run(name,cmd,success):
 p=subprocess.run(cmd,cwd=root,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=240)
 (root/'build'/('2c_'+name+'.log')).write_text(p.stdout)
 assert p.returncode==0,(name,p.returncode,p.stdout[-3000:])
 assert success in p.stdout,(name,'missing success marker',p.stdout[-3000:])
 assert 'SCRIPT ERROR' not in p.stdout and '\nERROR:' not in p.stdout,(name,p.stdout[-3000:])
 print('PASS',name,success,flush=True)
run('unit',[str(Path.home()/'godot/godot'),'--headless','--path','.','--script','res://tests/operations_unit.gd'],'OPERATIONS_UNIT_SUMMARY 38/38')
run('save',[str(Path.home()/'godot/godot'),'--headless','--path','.','--script','res://tests/save_test.gd'],'SUMMARY 35 / 35')
run('recruit_promotion',[str(Path.home()/'pwenv/bin/python'),'tools/actions_check.py'],'ACTIONS_ALL_PASS 23 cases 112 operations')
for s in ['s1_v3','s2_full','s3_early','s4_caps']:
 for seed in [7,2024,99991]:
  subprocess.run(['bash','tools/sim_run.sh',s,str(seed),'1500'],cwd=root,timeout=220,check=True)
  text=(root/'build'/('cmp_%s_%s.log'%(s,seed))).read_text()
  assert text.count('CMP PASS')==1 and 'CMP FAIL' not in text and 'FIRST_DIFF' not in text and 'SCRIPT ERROR' not in text and 'ERROR:' not in text,(s,seed,text)
  assert not re.search(r'errs [1-9]',text),(s,seed,text)
  print('PASS baseline',s,seed,'1500 ticks',flush=True)
run('operations',[str(Path.home()/'pwenv/bin/python'),'tools/operations_check.py'],'OPERATIONS_ALL_PASS 73 cases 2444 snapshots')
print('REGRESSION_2C_ALL_PASS',flush=True)
