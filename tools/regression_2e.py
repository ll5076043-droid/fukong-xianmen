from pathlib import Path
import subprocess
root=Path(__file__).resolve().parents[1]
def run(name,cmd,marker):
 p=subprocess.run(cmd,cwd=root,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,timeout=1200)
 (root/'build'/('2e_gate_'+name+'.log')).write_text(p.stdout)
 assert p.returncode==0 and marker in p.stdout and 'SCRIPT ERROR' not in p.stdout and '\nERROR:' not in p.stdout,(name,p.stdout[-3500:])
 print('PASS',name,marker,flush=True)
run('logic',['python3','tools/regression_2d.py'],'REGRESSION_2D_ALL_PASS')
run('ui_rules',['python3','tools/ui_rules_check.py'],'UI_RULES_ALL_PASS 570 scenarios 4101 snapshots')
run('ui_integration',[str(Path.home()/'godot/godot'),'--headless','--path','.','--script','tests/ui_integration_test.gd'],'UI_INTEGRATION_SUMMARY 57 PASS 0 FAIL')
run('ui_pick',[str(Path.home()/'godot/godot'),'--headless','--path','.','--script','tests/ui_pick_test.gd'],'UI_PICK_ALL_PASS 4')
print('REGRESSION_2E_ALL_PASS',flush=True)
