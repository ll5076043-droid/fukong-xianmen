# 2b 数值对照：真实 v6.9.6 simTick（无头 Chromium） vs Godot SectSim。
# 只在模拟调用期间把 Math.random 换成 mulberry32；特效函数（XF.*）置空，避免消耗随机数；
# 载入后把游戏速度设为 0，主循环不再调用 simTick；整段模拟在一次同步调用里完成（applyData 会重置 S）。
# 用法：~/pwenv/bin/python tools/sim_js.py <场景.json> <种子> <tick 数> <fukong-app 目录> <输出.json>
import json, subprocess, time, sys
from playwright.sync_api import sync_playwright
scen, seed, N, app, out = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4], sys.argv[5]
d = json.load(open(scen))
srv = subprocess.Popen([sys.executable, "-m", "http.server", "8799", "-d", app + "/web"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
time.sleep(1.5)
RUN = r"""([d, seed, N]) => {
  const G = window.__game, SC = window.__SC, XF = window.__XF;
  for (const k of Object.keys(XF)) if (typeof XF[k] === 'function' && k !== 'sim') XF[k] = function () {};
  SC._t.applyData(JSON.parse(JSON.stringify(d)));
  const S = G.S;
  if (S.buildings.length !== d.buildings.length) return {err: 'JS 丢了建筑 ' + S.buildings.length + '/' + d.buildings.length};
  d.buildings.forEach(function (b, i) { S.buildings[i].lvl = b.lvl; });   // JS 读档会把等级重置为 1，这里补回，和 Godot 起点一致
  (d._rt || []).forEach(function (r, i) { const x = S.disciples[i]; x.rank = r.rank; x.peak = r.peak; x.realm = r.realm; x.xp = r.xp; x.secl = r.secl; });
  if (d._edict) S.edict = JSON.parse(JSON.stringify(d._edict));
  function mulberry32(a){return function(){a|=0;a=a+0x6D2B79F5|0;var t=Math.imul(a^a>>>15,1|a);t=t+Math.imul(t^t>>>7,61|t)^t;return((t^t>>>14)>>>0)/4294967296}}
  const r = mulberry32(seed); let rn = 0; const R0 = Math.random;
  const snaps = [], errs = [];
  for (let i = 1; i <= N; i++) {
    // three.js 创建渲染对象时用 Math.random 生成 UUID（spawnOrb 里每个灵光 16 次）：这是渲染副作用，不是游戏逻辑，
    // 按调用栈分流到另一个随机源，不计入对照。
    Math.random = function () { const st = new Error().stack; if (st.indexOf("three.min.js") >= 0) return R0(); rn++; return r(); };
    try {
      S.t += 1 / 90; if (S.t >= 1) { S.t -= 1; S.day++; }
      G.sim();
    } catch (e) { errs.push(i + ': ' + e.message); }
    Math.random = R0;
    const m = document.getElementById('modal'); if (m) m.style.display = 'none';
    snaps.push({tick: S.tickN, rn: rn, day: S.day, t: S.t, res: Object.assign({}, S.res), rep: S.rep, evT: S.evT, wx: S.wx, wxT: S.wxT,
      brk: S.stats.break || 0, fail: S.stats.fail || 0, charge: S.edict.charge, buffT: S.edict.buffT, ach: Object.keys(S.ach).sort().join(','),
      ds: S.disciples.map(function (x) { return [x.realm, x.xp, x.secl, x.job, x.isl, x.nb || 0]; })});
  }
  return {snaps: snaps, errs: errs};
}"""
try:
    with sync_playwright() as p:
        b = p.chromium.launch(args=["--use-gl=swiftshader", "--enable-unsafe-swiftshader"]); pg = b.new_page()
        pg.goto("http://127.0.0.1:8799/css/game.css")
        pg.evaluate("s=>localStorage.setItem('xianxia-floating-sect-v1', s)", json.dumps({k: v for k, v in d.items() if not k.startswith('_')}))
        pg.goto("http://127.0.0.1:8799/index.html"); pg.wait_for_function("window.__ready", timeout=120000)
        pg.evaluate("window.__game.setSpeed(0)")   # 停住主循环里的 simTick，模拟只在下面一次同步调用里跑
        pg.wait_for_timeout(300)
        res = pg.evaluate(RUN, [d, seed, N])
        json.dump(res, open(out, "w"), ensure_ascii=False)
        print("JS_DONE", len(res.get("snaps", [])), "errs", len(res.get("errs", [])), res.get("err", ""), (res.get("errs") or [""])[0])
        b.close()
finally:
    srv.terminate()
