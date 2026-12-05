# pl-apple-trans / AppleTrans

English | [简体中文](README.zh-CN.md)

A deliberately thin Swift library exposing Apple's on-device machine
translation as a plain C ABI, designed to be loaded dynamically by
non-Swift hosts (Rust applications, JVM languages, etc.).

## What it provides

Only two exported functions, no more:

- `at_translate` -- batch machine translation (English -> Simplified
  Chinese) backed by the system `Translation` framework. JSON string
  array in, JSON string array out, synchronous with a caller-provided
  timeout (the async Apple API is bridged internally via semaphore).
- `at_tag` -- lemma / part-of-speech / proper-name tagging for a token
  list, backed by the system `NaturalLanguage` framework.

Design boundaries (intentional, enforced by `build.sh`):

- No third-party dependencies -- Apple system frameworks only.
- No linkage to any host project; holds no session state; no callbacks.

## Build

```bash
./build.sh          # builds libAppleTrans.dylib into dist/
```

Requires Xcode / Swift toolchain. The script also self-checks the
result: it verifies both symbols are exported and that the library did
not accidentally link any host-project symbols. The default build
directory is `${HOME}/build/pl-apple-trans`; override with
`PL_APPLE_TRANS_BUILD_DIR`.

## Integration

`at_translate` is a standard C function:

```c
int32_t at_translate(const char* texts_json,   // JSON ["a", "b"]
                     char* out,                // caller buffer
                     int32_t out_len,          // buffer capacity
                     int32_t timeout_ms);      // returns:
// 0 = success, 1 = partial/total failure, -1 = timeout,
// -2 = buffer too small, -3 = bad arguments
```

- Rust hosts: `libloading` + `dlopen`.
- JVM hosts: JNA `Native.load("AppleTrans", ...)` -- no glue needed.
- The output JSON is a string array parallel to the input; failed
  entries are empty strings.

## Consumers

- MePlayer (Tauri/Rust): loads the dylib at runtime for subtitle
  translation.
- BackTool (Java/JavaFX): clipboard translation, dual engine
  (Apple system translation / Baidu API).

## License

MIT -- see [LICENSE](LICENSE).
