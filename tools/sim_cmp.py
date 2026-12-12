# 逐 tick 比较两边快照；输出第一处不一致
import json, sys, math
js = json.load(open(sys.argv[1])); gd = json.load(open(sys.argv[2]))
A, B = js["snaps"], gd["snaps"]
def close(x, y):
    if isinstance(x, (int, float)) and isinstance(y, (int, float)):
        return math.isclose(float(x), float(y), rel_tol=1e-9, abs_tol=1e-7)
    if isinstance(x, list) and isinstance(y, list):
        return len(x) == len(y) and all(close(p, q) for p, q in zip(x, y))
    if isinstance(x, dict) and isinstance(y, dict):
        return set(x) == set(y) and all(close(x[k], y[k]) for k in x)
    return x == y
bad = None
for i, (a, b) in enumerate(zip(A, B)):
    for k in a:
        if not close(a[k], b.get(k)):
            bad = (i + 1, k, a[k], b.get(k)); break
    if bad: break
print("TICKS", len(A), len(B))
if bad:
    print("FIRST_DIFF tick=%d field=%s\n  JS=%s\n  GD=%s" % (bad[0], bad[1], json.dumps(bad[2], ensure_ascii=False)[:600], json.dumps(bad[3], ensure_ascii=False)[:600]))
    print("CMP FAIL")
else:
    last = A[-1]
    print("LAST day=%s rep=%.3f stone=%.3f pill=%.3f qi=%.3f brk=%s fail=%s rn=%s ach=%s" % (last["day"], last["rep"], last["res"]["stone"], last["res"]["pill"], last["res"]["qi"], last["brk"], last["fail"], last["rn"], last["ach"]))
    print("EVENTS", gd.get("events"))
    print("CMP PASS" if len(A) == len(B) else "CMP FAIL(len)")
