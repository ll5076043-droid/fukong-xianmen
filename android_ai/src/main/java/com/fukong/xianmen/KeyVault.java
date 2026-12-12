package com.fukong.xianmen;

import android.content.Context;
import android.content.SharedPreferences;
import android.security.keystore.KeyGenParameterSpec;
import android.security.keystore.KeyProperties;
import android.util.Base64;

import java.nio.charset.StandardCharsets;
import java.security.KeyStore;

import javax.crypto.Cipher;
import javax.crypto.KeyGenerator;
import javax.crypto.SecretKey;
import javax.crypto.spec.GCMParameterSpec;

/**
 * API Key 保险箱：用 Android Keystore 里的 AES-256-GCM 密钥加密后存进私有 SharedPreferences，不以明文落盘。
 * 密钥不可导出，卸载即销毁；Key 绑定到用户填写的服务商主机名，原生层只把它发往该主机。
 * 设备密钥库不可用时退化为仅内存保存（本次运行有效），并如实告知页面。
 */
final class KeyVault {
    private static final String ALIAS = "fukong_ai_key_v1";
    private static final String PREF = "ai_vault";
    private final SharedPreferences sp;
    private String memKey = null, memHost = "";
    private boolean memOnly = false;

    KeyVault(Context c) { sp = c.getSharedPreferences(PREF, Context.MODE_PRIVATE); }

    private static SecretKey secret() throws Exception {
        KeyStore ks = KeyStore.getInstance("AndroidKeyStore");
        ks.load(null);
        if (!ks.containsAlias(ALIAS)) {
            KeyGenerator g = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore");
            g.init(new KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT | KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .setKeySize(256).build());
            g.generateKey();
        }
        return ((KeyStore.SecretKeyEntry) ks.getEntry(ALIAS, null)).getSecretKey();
    }

    /** @return "secure"（已加密保存）/ "memory"（仅本次运行）/ "error:原因" */
    synchronized String set(String key, String host) {
        key = key == null ? "" : key.trim();
        if (key.isEmpty() || key.length() > 400) return "error:Key 为空或过长";
        memKey = key; memHost = host == null ? "" : host.toLowerCase();
        try {
            Cipher c = Cipher.getInstance("AES/GCM/NoPadding");
            c.init(Cipher.ENCRYPT_MODE, secret());
            byte[] ct = c.doFinal(key.getBytes(StandardCharsets.UTF_8));
            String enc = Base64.encodeToString(c.getIV(), Base64.NO_WRAP) + ":" + Base64.encodeToString(ct, Base64.NO_WRAP);
            sp.edit().putString("k", enc).putString("h", memHost).apply();
            memOnly = false;
            return "secure";
        } catch (Exception e) {
            sp.edit().remove("k").putString("h", memHost).apply();
            memOnly = true;
            return "memory";
        }
    }

    /**
     * Bind a newly selected host only before a key exists, or when it is the
     * same host. A page must not be able to retarget an existing API key.
     */
    synchronized boolean bindHost(String host) {
        if (!KeyPolicy.mayBind(get() != null, host(), host)) return false;
        memHost = KeyPolicy.normHost(host);
        sp.edit().putString("h", memHost).apply();
        return true;
    }

    synchronized String get() {
        if (memKey != null) return memKey;
        String enc = sp.getString("k", null);
        if (enc == null) return null;
        try {
            String[] p = enc.split(":");
            Cipher c = Cipher.getInstance("AES/GCM/NoPadding");
            c.init(Cipher.DECRYPT_MODE, secret(), new GCMParameterSpec(128, Base64.decode(p[0], Base64.NO_WRAP)));
            memKey = new String(c.doFinal(Base64.decode(p[1], Base64.NO_WRAP)), StandardCharsets.UTF_8);
            return memKey;
        } catch (Exception e) {
            return null;
        }
    }

    synchronized String host() { return memHost != null && !memHost.isEmpty() ? memHost : sp.getString("h", ""); }

    synchronized void clear() {
        memKey = null; memHost = ""; memOnly = false;
        sp.edit().clear().apply();
    }

    /** 给页面看的信息：只有掩码，不含 Key 本身 */
    synchronized String info() {
        String k = get();
        String mask = "";
        if (k != null) mask = k.length() <= 8 ? "****" : k.substring(0, Math.min(3, k.length())) + "****" + k.substring(k.length() - 4);
        return "{\"has\":" + (k != null) + ",\"mask\":" + AiHttp.jsQuote(mask) + ",\"host\":" + AiHttp.jsQuote(host())
                + ",\"secure\":" + (k != null && !memOnly) + "}";
    }
}
