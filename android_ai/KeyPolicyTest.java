package com.fukong.xianmen;

/** JVM 单测：Key 域名绑定规则（与 APK 内同一份 KeyPolicy.java）。usage: java -cp out com.fukong.xianmen.KeyPolicyTest */
public class KeyPolicyTest {
    static int pass = 0, fail = 0;
    static void ok(String n, boolean c) { if (c) pass++; else fail++; System.out.println((c ? "PASS " : "FAIL ") + n); }
    public static void main(String[] a) {
        ok("bind_without_key", KeyPolicy.mayBind(false, "api.deepseek.com", "evil.example.com"));
        ok("bind_first_time", KeyPolicy.mayBind(true, "", "api.deepseek.com"));
        ok("bind_same_host_case", KeyPolicy.mayBind(true, "api.deepseek.com", " API.DeepSeek.com "));
        ok("reject_rebind_existing_key", !KeyPolicy.mayBind(true, "api.deepseek.com", "evil.example.com"));
        ok("reject_empty_host", !KeyPolicy.mayBind(false, "", "  "));
        ok("reject_null_host", !KeyPolicy.mayBind(false, "x", null));
        ok("send_bound_host", KeyPolicy.maySend("api.anthropic.com", "API.ANTHROPIC.COM"));
        ok("block_other_host", !KeyPolicy.maySend("api.anthropic.com", "api.anthropic.com.evil.io"));
        ok("block_unbound", !KeyPolicy.maySend("", "api.anthropic.com"));
        System.out.println(pass + "/" + (pass + fail) + " passed");
        System.exit(fail == 0 ? 0 : 1);
    }
}
