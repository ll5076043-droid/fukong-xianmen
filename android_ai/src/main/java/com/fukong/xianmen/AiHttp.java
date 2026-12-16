package com.fukong.xianmen;

import java.io.ByteArrayOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.util.Locale;
import java.util.function.Predicate;
import java.net.SocketTimeoutException;
import java.net.URL;
import java.nio.charset.StandardCharsets;
import java.util.Map;
import java.util.Set;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.ScheduledFuture;
import java.util.concurrent.TimeUnit;

/**
 * 云端天道 / NPC 对话的原生 HTTP 通道（纯 Java，不依赖 Android 类，便于在 JVM 上单测）。
 * 页面源是 appassets.androidplatform.net，多数模型服务商不允许浏览器跨域，所以请求由原生层发出：
 * - 只允许 POST 到 https；http 仅限本机/局域网地址（自建模型）。
 * - 两路并发，整体超时（连接 + 读取）到点强制断开；可按 id 取消。
 * - 响应体上限 512KB。状态码：≥100 为 HTTP 状态；-1 网络错误，-2 超时，-3 已取消，-4 地址不允许。
 */
public final class AiHttp {
    public interface Done { void done(int id, int status, String body, String err); }
    /** v6.9.6 流式：每读到一段文字回调一次（UTF-8 按字符解码，不会截断多字节字） */
    public interface Chunk { void chunk(int id, String text); }

    static final int MAX_BODY = 512 * 1024;
    private final ExecutorService pool = Executors.newFixedThreadPool(2);
    private final ScheduledExecutorService timer = Executors.newSingleThreadScheduledExecutor();
    private final Map<Integer, HttpURLConnection> live = new ConcurrentHashMap<>();
    private final Set<Integer> cancelled = ConcurrentHashMap.newKeySet();
    private final Set<Integer> timedOut = ConcurrentHashMap.newKeySet();

    /** 返回 null 表示允许；否则是拒绝原因 */
    public static String checkUrl(String u) {
        return checkUrl(u, host -> true); // JVM mock: no Android dependency
    }

    /** Android supplies its effective host-specific cleartext policy. Never perform DNS here. */
    public static String checkUrl(String u, Predicate<String> permitsCleartext) {
        try {
            URL url = new URL(u);
            String host = url.toURI().getHost();
            if (host == null || url.getUserInfo() != null) return "主机名或地址格式不正确";
            String h = host.toLowerCase(Locale.ROOT);
            // Numeric address forms (including hex/short IPv4) must be canonical dotted decimal.
            boolean numeric = h.matches("(?:[0-9]+|0x[0-9a-f]+)(?:\\.(?:[0-9]+|0x[0-9a-f]+))*\\.?");
            int[] ip = numeric ? parseIPv4(h) : null;
            if (numeric && ip == null) return "IPv4 地址必须使用规范的点分十进制";
            if ("https".equals(url.getProtocol())) return null;
            if (!"http".equals(url.getProtocol())) return "只支持 http/https";
            if (!(h.equals("localhost") || h.equals("127.0.0.1") || isRfc1918(ip)))
                return "为保护 API Key，公网地址必须使用 https";
            return permitsCleartext.test(h) ? null : "此主机不在 Android 明文白名单，请使用 https";
        } catch (Exception e) {
            return "地址或网络安全策略无效";
        }
    }

    private static int[] parseIPv4(String host) {
        String[] parts = host.split("\\.", -1);
        if (parts.length != 4) return null;
        int[] ip = new int[4];
        for (int i = 0; i < 4; i++) {
            if (!parts[i].matches("0|[1-9][0-9]{0,2}")) return null;
            ip[i] = Integer.parseInt(parts[i]);
            if (ip[i] > 255) return null;
        }
        return ip;
    }

    private static boolean isRfc1918(int[] ip) {
        return ip != null && (ip[0] == 10 || (ip[0] == 192 && ip[1] == 168)
                || (ip[0] == 172 && ip[1] >= 16 && ip[1] <= 31));
    }

    public static String hostOf(String u) {
        try { return new URL(u).getHost().toLowerCase(Locale.ROOT); } catch (Exception e) { return ""; }
    }

    public void post(final int id, final String url, final Map<String, String> headers, final String body,
                     int timeoutMs, final Done cb) { post(id, url, headers, body, timeoutMs, null, cb); }

    /**
     * 流式 POST：2xx 响应按段回调 onChunk（可在任意时刻 cancel(id) 中断，之后不再回调 chunk），结束时 cb 收到全文；
     * 错误状态（≥400）不分段，整段交给 cb。整体超时与 post 相同。
     */
    public void postStream(final int id, final String url, final Map<String, String> headers, final String body,
                           int timeoutMs, final Chunk onChunk, final Done cb) { post(id, url, headers, body, timeoutMs, onChunk, cb); }

    private void post(final int id, final String url, final Map<String, String> headers, final String body,
                     int timeoutMs, final Chunk onChunk, final Done cb) {
        final String bad = checkUrl(url);
        if (bad != null) { cb.done(id, -4, "", bad); return; }
        final int to = Math.max(3000, Math.min(timeoutMs, 120000));
        final ScheduledFuture<?>[] guard = new ScheduledFuture<?>[1];
        guard[0] = timer.schedule(() -> { timedOut.add(id); kill(id); }, to, TimeUnit.MILLISECONDS);
        pool.execute(() -> {
            HttpURLConnection c = null;
            int status; String out = ""; String err = "";
            try {
                if (cancelled.remove(id)) { cb.done(id, -3, "", "已取消"); return; }
                c = (HttpURLConnection) new URL(url).openConnection();
                live.put(id, c);
                c.setInstanceFollowRedirects(false);
                c.setConnectTimeout(Math.min(to, 15000));
                c.setReadTimeout(to);
                c.setRequestMethod("POST");
                c.setDoOutput(true);
                c.setUseCaches(false);
                c.setRequestProperty("Content-Type", "application/json; charset=utf-8");
                c.setRequestProperty("Accept", onChunk != null ? "text/event-stream, application/json" : "application/json");
                if (headers != null) for (Map.Entry<String, String> e : headers.entrySet()) {
                    String k = e.getKey();
                    if (k == null || k.isEmpty() || k.indexOf('\n') >= 0 || k.indexOf('\r') >= 0) continue;
                    String v = e.getValue() == null ? "" : e.getValue().replace("\r", "").replace("\n", "");
                    c.setRequestProperty(k, v);
                }
                byte[] b = (body == null ? "" : body).getBytes(StandardCharsets.UTF_8);
                // 不用 setFixedLengthStreamingMode：流式模式下 401 会被 HttpURLConnection 吞掉错误响应体（请求体很小，缓冲无妨）
                try (OutputStream os = c.getOutputStream()) { os.write(b); }
                status = c.getResponseCode();
                InputStream in = status >= 400 ? c.getErrorStream() : c.getInputStream();
                out = in == null ? "" : (onChunk != null && status < 300 ? readStream(id, in, onChunk) : read(in));
            } catch (SocketTimeoutException e) {
                status = -2; err = "请求超时";
            } catch (IOException e) {
                if (timedOut.contains(id)) { status = -2; err = "请求超时"; }
                else if (cancelled.contains(id)) { status = -3; err = "已取消"; }
                else { status = -1; err = e.getClass().getSimpleName() + (e.getMessage() == null ? "" : ": " + e.getMessage()); }
            } catch (Exception e) {
                status = -1; err = e.getClass().getSimpleName() + (e.getMessage() == null ? "" : ": " + e.getMessage());
            } finally {
                guard[0].cancel(false);
                live.remove(id);
                if (c != null) c.disconnect();
            }
            if (timedOut.remove(id)) { status = -2; err = "请求超时"; out = ""; }
            if (cancelled.remove(id)) { status = -3; err = "已取消"; out = ""; }
            cb.done(id, status, out, err);
        });
    }

    public void cancel(int id) { cancelled.add(id); kill(id); }

    private void kill(int id) {
        HttpURLConnection c = live.get(id);
        if (c != null) try { c.disconnect(); } catch (Exception ignored) { }
    }

    public void shutdown() { pool.shutdownNow(); timer.shutdownNow(); }

    private static String read(InputStream in) throws IOException {
        try (InputStream s = in) {
            ByteArrayOutputStream bo = new ByteArrayOutputStream();
            byte[] buf = new byte[8192];
            int n, tot = 0;
            while ((n = s.read(buf)) > 0) {
                tot += n;
                if (tot > MAX_BODY) throw new IOException("响应过大");
                bo.write(buf, 0, n);
            }
            return new String(bo.toByteArray(), StandardCharsets.UTF_8);
        }
    }

    private String readStream(int id, InputStream in, Chunk onChunk) throws IOException {
        try (java.io.Reader r = new java.io.InputStreamReader(in, StandardCharsets.UTF_8)) {
            StringBuilder all = new StringBuilder();
            char[] buf = new char[2048];
            int n;
            while ((n = r.read(buf)) > 0) {
                if (cancelled.contains(id) || timedOut.contains(id)) throw new IOException("中断");
                all.append(buf, 0, n);
                if (all.length() > MAX_BODY) throw new IOException("响应过大");
                onChunk.chunk(id, new String(buf, 0, n));
            }
            return all.toString();
        }
    }

    /** JSON 字符串字面量（供 evaluateJavascript 回调使用） */
    public static String jsQuote(String s) {
        if (s == null) return "\"\"";
        StringBuilder b = new StringBuilder(s.length() + 16).append('"');
        for (int i = 0; i < s.length(); i++) {
            char ch = s.charAt(i);
            switch (ch) {
                case '"': b.append("\\\""); break;
                case '\\': b.append("\\\\"); break;
                case '\n': b.append("\\n"); break;
                case '\r': b.append("\\r"); break;
                case '\t': b.append("\\t"); break;
                case '\u2028': b.append("\\u2028"); break;
                case '\u2029': b.append("\\u2029"); break;
                case '<': b.append("\\u003c"); break;
                default:
                    if (ch < 0x20) b.append(String.format("\\u%04x", (int) ch));
                    else b.append(ch);
            }
        }
        return b.append('"').toString();
    }
}
