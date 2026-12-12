package com.fukong.xianmen;

/** API Key 与服务商域名的绑定规则。无 Android 依赖，便于在 JVM 上单测（tools/KeyPolicyTest.java）。 */
final class KeyPolicy {
    private KeyPolicy() {}

    static String normHost(String host) { return host == null ? "" : host.trim().toLowerCase(); }

    /**
     * 页面切换 Base URL 时能否把绑定改到 next：
     * 还没有 Key、或尚未绑定、或就是同一个域名时可以；已有 Key 时不允许页面把它改绑到别的域名，
     * 必须重新输入并保存 Key（keySet）才会建立新的绑定。空域名一律拒绝。
     */
    static boolean mayBind(boolean hasKey, String current, String next) {
        String n = normHost(next), c = normHost(current);
        if (n.isEmpty()) return false;
        return !hasKey || c.isEmpty() || c.equals(n);
    }

    /** 发请求时 Key 只能发往绑定的域名。 */
    static boolean maySend(String bound, String target) {
        String b = normHost(bound), t = normHost(target);
        return !b.isEmpty() && b.equals(t);
    }
}
