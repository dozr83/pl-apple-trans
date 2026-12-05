# pl-apple-trans / AppleTrans

[English](README.md) | 简体中文

一个刻意做薄的 Swift 库，把 Apple 的设备端机器翻译封装成纯 C ABI，
供非 Swift 宿主（Rust 应用、JVM 语言等）动态加载使用。

## 提供什么

只导出两个函数，不多不少：

- `at_translate` -- 批量机器翻译（英文 -> 简体中文），底层是系统
  `Translation` 框架。JSON 字符串数组进、JSON 字符串数组出，同步
  调用并支持调用方指定超时（Apple 的异步 API 在库内通过信号量桥接）。
- `at_tag` -- 对分词结果做词元 / 词性 / 专有名词类型标注，底层是
  系统 `NaturalLanguage` 框架。

设计边界（刻意为之，由 `build.sh` 强制校验）：

- 零第三方依赖 -- 只用 Apple 系统框架。
- 不链接任何宿主项目；不持有会话状态；无回调。

## 构建

```bash
./build.sh          # 构建出 dist/libAppleTrans.dylib
```

需要 Xcode / Swift 工具链。脚本会自检产物：验证两个符号已导出，
且库没有意外链接宿主项目符号。默认构建目录为
`${HOME}/build/pl-apple-trans`，可用 `PL_APPLE_TRANS_BUILD_DIR` 覆盖。

## 集成

`at_translate` 是标准 C 函数：

```c
int32_t at_translate(const char* texts_json,   // JSON ["a", "b"]
                     char* out,                // 调用方缓冲区
                     int32_t out_len,          // 缓冲区容量
                     int32_t timeout_ms);      // 返回值：
// 0 = 成功，1 = 部分/全部失败，-1 = 超时，
// -2 = 缓冲区过小，-3 = 参数错误
```

- Rust 宿主：`libloading` + `dlopen`。
- JVM 宿主：JNA `Native.load("AppleTrans", ...)` -- 无需任何胶水。
- 输出 JSON 为与输入平行的字符串数组；失败条目为空字符串。

## 使用方

- MePlayer（Tauri/Rust）：运行时加载 dylib 做字幕翻译。
- BackTool（Java/JavaFX）：剪贴板翻译，双引擎
  （Apple 系统翻译 / 百度 API）。

## 协议

MIT -- 见 [LICENSE](LICENSE)。
