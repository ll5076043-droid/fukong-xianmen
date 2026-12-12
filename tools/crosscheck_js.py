# 反向兼容：Godot 写出的存档交给 three.js v6.9.6 读取（无头 Chromium）。
# 用法：~/pwenv/bin/python tools/crosscheck_js.py <godot存档.json> <fukong-app 目录>
import json, subprocess, time, sys
from playwright.sync_api import sync_playwright
save, app = sys.argv[1], sys.argv[2]
srv = subprocess.Popen([sys.executable, "-m", "http.server", "8799", "-d", app + "/web"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
time.sleep(1.5)
raw = open(save).read(); d = json.loads(raw); errs = []
try:
    with sync_playwright() as p:
        b = p.chromium.launch(args=["--use-gl=swiftshader", "--enable-unsafe-swiftshader"])
        pg = b.new_page(); pg.on("pageerror", lambda e: errs.append(str(e)))
        pg.goto("http://127.0.0.1:8799/css/game.css")
        pg.evaluate("s=>localStorage.setItem(xianxia-floating-sect-v1, s)", raw)
        pg.goto("http://127.0.0.1:8799/index.html"); pg.wait_for_function("window.__ready", timeout=120000); pg.wait_for_timeout(1000)
        st = pg.evaluate("(()=>{const S=window.__game.S;return {b:S.buildings.length,d:S.disciples.length,lvl:S.level,names:S.disciples.map(x=>x.name).join(,)}})()")
        ok = st["b"] == len(d["buildings"]) and st["d"] == len(d["disciples"]) and st["lvl"] == d["level"] and not errs
        print("JS_READ", json.dumps(st, ensure_ascii=False)); print("PAGE_ERRORS", len(errs)); print("CROSSCHECK", "PASS" if ok else "FAIL")
        b.close()
finally:
    srv.terminate()
