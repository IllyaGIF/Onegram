OneGram is an unofficial Telegram client for iOS 3–27; it supports architectures such as armv6, armv7, and arm64.

Run `./build.sh` and select an edition. The two IPAs are written to `theos/build/releases/`.

| Edition | Command | 32-bit devices | 64-bit devices |
| --- | --- | --- | --- |
| Onegram Classic | `./build.sh --build classic` | armv6 from iOS 3.0 (SDK 3.1.3), armv7 from iOS 4.3 (SDK 6.1) | arm64 from iOS 7.0 (SDK 10.3) |
| Onegram | `./build.sh --build onegram` | armv7 from iOS 7.0 (SDK 10.3) | arm64 from iOS 11.0 (SDK 13.7) |

Use **Onegram Classic** on 64-bit devices running iOS 7–10. The minimum version in the Onegram IPA is 7.0 for its 32-bit slice. Its 64-bit slice requires iOS 11. Both editions share the same bundle identifier and replace each other when installed.

Set `ONEGRAM_SKIP_DEVICE_INSTALL=1` to build without installing on a device.


Credits
Telegram for iOS by Peter Iakovlev and Telegram Messenger — the original codebase Onegram is built on
https://github.com/peter-iakovlev/Telegram
