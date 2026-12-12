from pathlib import Path
import subprocess
root=Path(__file__).resolve().parents[1]
def run(name,cmd,marker):
 p=subprocess.run(cmd,cwd=root,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,timeout=1200)
 (root/'build'/('gate_'+name+'.log')).write_text(p.stdout)
 assert p.returncode==0 and marker in p.stdout and 'SCRIPT ERROR' not in p.stdout and '\nERROR:' not in p.stdout,(name,p.stdout[-3000:])
 print('PASS',name,marker,flush=True)
run('state',['python3','tools/world_state_check.py'],'WORLD_STATE_ALL_PASS')
run('core',['python3','tools/world_core_check.py'],'WORLD_CORE_ALL_PASS')
run('system',['python3','tools/world_system_check.py'],'WORLD_SYSTEM_ALL_PASS')
run('integration',[str(Path.home()/'godot/godot'),'--headless','--path','.','--script','tests/runtime_integration_test.gd'],'RUNTIME_INTEGRATION_ALL_PASS 15')
run('2c',['python3','tools/regression_2c.py'],'REGRESSION_2C_ALL_PASS')
print('REGRESSION_2D_ALL_PASS',flush=True)
