# FukongAI — Godot 4.7.2 Android v2 plugin

This is the stage 3a native transport/key-vault foundation, not a completed AI gameplay migration or an APK.

## Build

1. Install the matching Godot Android export templates and Android SDK platform/build-tools 35.
2. From project root: `python3 tools/prepare_ai_android.py` (extracts compile-only Java API from the installed real Godot AAR; no engine stub).
3. `cd android_ai && ./gradlew assembleRelease --no-daemon`.
4. Output: `build/outputs/aar/FukongAI-release.aar`.

The wrapper is pinned to Gradle 8.11.1 with the official SHA-256. Gradle may require network access for Google/Maven dependencies. Two workers and a 768 MB heap keep resource usage bounded. No system configuration modifications are required.

## Interface

Plugin name: `FukongAI`. Manifest registration uses `org.godotengine.plugin.v2.FukongAI`.

- `keySet(key, url)`: host-bound Android Keystore AES-GCM; returns `secure`, `memory`, or an error. Keystore failure is explicitly memory-only.
- `keyInfo()`: JSON status/mask/host; never returns the stored key.
- `keyClear()`: cancel outstanding requests and erase stored key.
- `urlCheck(url)`: reject public HTTP. Local/private literal IPv4 and localhost/.local retain original compatibility.
- `postStream(id, url, headersJson, body, timeoutMs)`: substitute `{{KEY}}` inside native headers only after host-binding checks. Redirects are disabled.
- `cancel(id)`.
- Signals: `http_chunk(id, text)`, `http_done(id, status, body, error)`.

`core/ai_transport.gd` wraps this singleton. Desktop fallback is intentionally memory-only, HTTPRequest-based, and buffered (not real-time streaming). `core/ai_sse.gd` parses OpenAI-compatible text chunks and JSON responses; other provider dialects are pending.

Copied original AiHttp/KeyVault/KeyPolicy implementations preserve existing rules. The plugin bridge suppresses provider error bodies and exception detail, to avoid leaking credentials through errors. Streaming response content is still untrusted content and must never be treated as code/instructions.

## Not yet done

AAR inclusion/export into the Android host; runtime device plugin loading; encrypted persistence/device restart tests; AI settings UI; orchestration/stale-save guards; automatic Tiandao calls; NPC dialogue/intent conversion; historian/provider compatibility. Do not mark all of stage 3 complete from the foundation tests.

No real API key was used. Test keys are public mock placeholders. No real device/emulator acceptance has been performed.
