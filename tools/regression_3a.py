from pathlib import Path
import subprocess,sys,time
root=Path(__file__).resolve().parents[1]
home=Path.home()
godot=str(home/'godot/godot')
def run(name,cmd,marker,timeout=45):
 p=subprocess.run(cmd,cwd=root,capture_output=True,text=True,timeout=timeout)
 text=p.stdout+p.stderr
 (root/'build'/('3a_gate_'+name+'.log')).write_text(text)
 assert p.returncode==0 and marker in text and 'SCRIPT ERROR' not in text and '\nERROR:' not in text,(name,text[-4000:])
 print('PASS',name,marker,flush=True)
run('policy',[sys.executable,'tools/ai_policy_check.py'],'AI_POLICY_ALL_PASS 74 scenarios 134 checks')
run('security',[godot,'--headless','--path','.', '--script','tests/ai_security_test.gd'],'AI_SECURITY_ALL_PASS 32')
out=home/'work/ai-java-tests';out.mkdir(parents=True,exist_ok=True)
src=root/'android_ai/src/main/java/com/fukong/xianmen'
p=subprocess.run(['javac','-classpath',str(root/'android_ai/libs/godot-api.jar')+':'+str(home/'android-sdk/platforms/android-35/android.jar'),'-d',str(out),*map(str,src.glob('*.java')),str(root/'android_ai/AiHttpTest.java'),str(root/'android_ai/KeyPolicyTest.java')],capture_output=True,text=True)
assert p.returncode==0,p.stderr
print('PASS java_compile actual Godot API + Android 35 API',flush=True)
run('key_policy',['java','-cp',str(out),'com.fukong.xianmen.KeyPolicyTest'],'9/9 passed')
mock=next(home.glob('handoff-v6.9.6/*/03-源码/fukong-app/tools/mock_llm.py'))
server=subprocess.Popen([sys.executable,str(mock),'18790'],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
try:
 time.sleep(.5)
 run('native_http',['java','-cp',str(out),'AiHttpTest','http://localhost:18790'],'SUMMARY 9 / 9')
 run('gd_http',[godot,'--headless','--path','.', '--script','tests/ai_http_test.gd'],'AI_HTTP_ALL_PASS 7')
finally:
 server.terminate();server.wait(timeout=5)
print('REGRESSION_3A_ALL_PASS',flush=True)
