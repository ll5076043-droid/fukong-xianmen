import com.fukong.xianmen.AiHttp;

import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;

/** 在 JVM 上单测原生 HTTP 通道（与 APK 内同一份 AiHttp.java）。usage: java AiHttpTest http://localhost:8790 */
public class AiHttpTest {
    static int pass = 0, fail = 0;
    static void ok(String n, boolean c, Object info) { if (c) pass++; else fail++; System.out.println((c ? "PASS " : "FAIL ") + n + " " + info); }
    static class R { int st; String body, err; long ms; }
    static R call(AiHttp h, String url, String auth, String model, int to, Integer cancelAfter) throws Exception {
        CountDownLatch l = new CountDownLatch(1); R r = new R(); long t0 = System.currentTimeMillis();
        Map<String, String> hd = new HashMap<>(); hd.put("Authorization", auth);
        int id = (int) (Math.random() * 1e6);
        h.post(id, url, hd, "{\"model\":\"" + model + "\",\"messages\":[{\"role\":\"system\",\"content\":\"#task=test\"}]}", to,
                (i, st, b, e) -> { r.st = st; r.body = b; r.err = e; r.ms = System.currentTimeMillis() - t0; l.countDown(); });
        if (cancelAfter != null) { Thread.sleep(cancelAfter); h.cancel(id); }
        l.await(30, TimeUnit.SECONDS); return r;
    }
    static boolean urlRules() {
        java.util.function.Predicate<String> shipped = h -> h.equals("localhost") || h.equals("127.0.0.1") || h.equals("10.0.2.2");
        for (String host : new String[]{"LOCALHOST", "127.0.0.1", "10.0.2.2"})
            if (AiHttp.checkUrl("http://" + host + ":8790/v1", shipped) != null) return false;
        for (String host : new String[]{"192.168.1.5", "172.16.0.1", "172.31.255.255", "10.1.2.3"}) {
            String url = "http://" + host + "/v1";
            if (AiHttp.checkUrl(url) != null || AiHttp.checkUrl(url, shipped) == null
                    || AiHttp.checkUrl(url, host::equals) != null) return false;
        }
        for (String host : new String[]{"10.0.0.256", "192.168.999.1", "10.000.0.1", "010.0.0.1", "10.1",
                "10..1.2", "10.1.2.3.", "2130706433", "0x7f.0.0.1"})
            for (String scheme : new String[]{"http", "https"})
                if (AiHttp.checkUrl(scheme + "://" + host + "/v1") == null) return false;
        for (String host : new String[]{"172.32.0.1", "172.15.255.255", "127.0.0.2", "model.local", "example.com"})
            if (AiHttp.checkUrl("http://" + host + "/v1", h -> true) == null) return false;
        return AiHttp.checkUrl("https://api.deepseek.com/chat/completions", h -> false) == null
                && AiHttp.checkUrl("ftp://x/y") != null;
    }
    public static void main(String[] a) throws Exception {
        String base = a[0] + "/v1/chat/completions"; AiHttp h = new AiHttp();
        R r = call(h, base, "Bearer sk-x", "mock-ok", 10000, null);
        ok("native_post_ok", r.st == 200 && r.body.contains("choices"), r.st + " " + r.ms + "ms");
        r = call(h, base, "Bearer bad", "mock-ok", 10000, null);
        ok("native_401_body_read", r.st == 401 && r.body.contains("invalid_api_key"), r.st + " " + r.body + " " + r.err);
        r = call(h, base, "Bearer sk-x", "mock-slow", 3000, null);
        ok("native_timeout", r.st == -2 && r.ms < 4500, r.st + " " + r.ms + "ms " + r.err);
        r = call(h, base, "Bearer sk-x", "mock-slow", 20000, 500);
        ok("native_cancel", r.st == -3 && r.ms < 2500, r.st + " " + r.ms + "ms");
        r = call(h, "http://example.com/v1/chat/completions", "Bearer sk-x", "mock-ok", 5000, null);
        ok("native_public_http_blocked", r.st == -4 && r.err.contains("https"), r.err);
        ok("native_url_rules", urlRules(), "Java URL rules + host-specific policy");
        CountDownLatch l2 = new CountDownLatch(2); int[] sts = new int[2];
        for (int k = 0; k < 2; k++) { final int kk = k; Map<String, String> hd = new HashMap<>(); hd.put("Authorization", "Bearer sk-x");
            h.post(900 + k, base, hd, "{\"model\":\"mock-ok\",\"messages\":[]}", 8000, (i, st, b, e) -> { sts[kk] = st; l2.countDown(); }); }
        l2.await(20, TimeUnit.SECONDS);
        ok("native_two_parallel", sts[0] == 200 && sts[1] == 200, sts[0] + "," + sts[1]);
        // v6.9.6 流式：分段回调、拼起来等于全文；中途取消后不再回调、状态 -3
        {
            CountDownLatch l3 = new CountDownLatch(1); StringBuilder got = new StringBuilder(); int[] n = {0}; R r3 = new R(); long t3 = System.currentTimeMillis();
            Map<String, String> hd = new HashMap<>(); hd.put("Authorization", "Bearer sk-x");
            h.postStream(7001, base, hd, "{\"model\":\"mock-ok\",\"stream\":true,\"messages\":[{\"role\":\"system\",\"content\":\"#task=npc\"},{\"role\":\"user\",\"content\":\"宗主说：「拜会」\"}]}", 10000,
                    (i, t) -> { synchronized (got) { got.append(t); n[0]++; } },
                    (i, st, b, e) -> { r3.st = st; r3.body = b; r3.err = e; r3.ms = System.currentTimeMillis() - t3; l3.countDown(); });
            l3.await(20, TimeUnit.SECONDS);
            ok("native_stream_chunks", r3.st == 200 && n[0] >= 2 && got.toString().equals(r3.body) && r3.body.contains("data: [DONE]") && r3.body.contains("chat.completion.chunk"), r3.st + " chunks=" + n[0] + " len=" + r3.body.length());
            CountDownLatch l4 = new CountDownLatch(1); int[] after = {0}; boolean[] stop = {false}; R r4 = new R(); long t4 = System.currentTimeMillis();
            h.postStream(7002, base, hd, "{\"model\":\"mock-slowstream\",\"stream\":true,\"messages\":[{\"role\":\"system\",\"content\":\"#task=npc\"},{\"role\":\"user\",\"content\":\"宗主说：「拜会」\"}]}", 20000,
                    (i, t) -> { if (stop[0]) after[0]++; },
                    (i, st, b, e) -> { r4.st = st; r4.err = e; r4.ms = System.currentTimeMillis() - t4; l4.countDown(); });
            Thread.sleep(700); stop[0] = true; h.cancel(7002);
            l4.await(10, TimeUnit.SECONDS); Thread.sleep(400);
            ok("native_stream_cancel", r4.st == -3 && after[0] == 0 && r4.ms < 2500, r4.st + " " + r4.ms + "ms chunksAfterCancel=" + after[0]);
        }
        System.out.println("JSQUOTE " + AiHttp.jsQuote("a\"b\\c\nd\u2028e</script>\u0001中文"));
        h.shutdown();
        System.out.println("SUMMARY " + pass + " / " + (pass + fail));
    }
}
