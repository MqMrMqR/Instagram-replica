# Contributing to Instagram-replica

A useful contribution can be a reproduction, a design observation, a test or a small patch. You can start without an Instagram account. Please follow our [code of conduct](CODE_OF_CONDUCT.md).

## Pick one change

- **No code required.** Try the [Inbox header test](https://github.com/MqMrMqR/Instagram-replica/issues/8) with a fictional conversation. Comment with your device, iOS version, steps and how often the problem occurred.
- **First pull request.** Choose [one demo detail](https://github.com/MqMrMqR/Instagram-replica/issues/14) or [one test fixture](https://github.com/MqMrMqR/Instagram-replica/issues/3).
- **SwiftUI and playback.** Browse [open tasks](https://github.com/MqMrMqR/Instagram-replica/issues?q=is%3Aissue%20is%3Aopen%20label%3A%22help%20wanted%22) or try the [weekly challenges](README.md#weekly-challenges).

Read recent comments and linked pull requests first. Say which part you plan to tackle to avoid duplicate work. If someone is already coding, an independent test on another screen size is useful.

## Run the demo

Fork the repository, clone your fork and create a branch from an up-to-date `main`. Open `InstagramLike.xcodeproj` in Xcode, select the **InstagramLike** scheme and run on an iPhone simulator with iOS 17 or later. The offline demo requires no server, third-party package or API key.

| Area | Starting point |
| --- | --- |
| Dock and screen transitions | [RootView.swift](InstagramLike/App/RootView.swift) |
| Inbox and Notes | [MessagesScreen.swift](InstagramLike/Screens/MessagesScreen.swift) and [NoteBubble.swift](InstagramLike/Components/NoteBubble.swift) |
| Reels and comments | [ReelsScreen.swift](InstagramLike/Screens/ReelsScreen.swift) and [FullWidthComments.swift](InstagramLike/Components/FullWidthComments.swift) |
| Sample content | [DemoContent.swift](InstagramLike/Models/DemoContent.swift) and [PreviewStudio.swift](InstagramLike/Models/PreviewStudio.swift) |
| Offline tests | [OfflineTests.swift](Tests/OfflineTests.swift) |

## Check your change

Use the bundled demo data. Stage only the files you intend to share, then run these checks from the repository root on a Mac with Xcode.

```sh
git diff --cached --check
xcrun python3 Scripts/check_public.py
sh Scripts/test.sh
```

For account, feed or storage changes, boot an iPhone simulator and run `sh Scripts/test.sh booted`. With multiple simulators, replace `booted` with the target UDID. The extra tests use temporary profiles and a separate save directory.

The public file check uses a narrow allowlist. For a new resource, explain its origin and add only its specific path if necessary. Keep credentials, personal exports, backups, signing settings and private media out of commits. Review the [asset terms](ASSET_SOURCES.md) before proposing new artwork.

For UI work, try a small and a large iPhone and include [accessibility checks](ACCESSIBILITY.md) relevant to the change. For stored data, switch local profiles and relaunch. Keep older saved data readable.

## Submit a pull request

Open a focused pull request against `main`. Link the issue, explain what changed and give steps someone else can follow. Use `Closes #123` only for a complete fix. For partial work, write `Refs #123` and name what remains. Share test results and any checks you could not run. A short demo using fictional data helps with visual changes.

Drafts and AI-assisted contributions are welcome. Review generated work, check its sources and test it yourself. Never paste secrets or private data into a prompt. Keep public project text in English.

[Report a bug or suggest an improvement](https://github.com/MqMrMqR/Instagram-replica/issues/new/choose) or [ask a question in Discussions](https://github.com/MqMrMqR/Instagram-replica/discussions). Send sensitive findings through [private reporting](SECURITY.md).
