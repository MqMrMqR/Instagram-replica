[![Watch the Instagram-replica demo — Home and Messages on iPhone](https://repository-images.githubusercontent.com/1502055424/2cff1b3e-ad96-4f0a-8684-52152d1d8a72)](#demo)

# Instagram-replica · Instagram Clone for iOS

**See the same post from two accounts on one iPhone.** Instagram-replica is an unofficial SwiftUI recreation of Instagram. Mix photos and videos in a carousel, switch profiles to see it in the feed, or write both sides of a DM conversation.

The demo runs offline on **iOS 17+** without an Instagram login, API key, or server. The project is independent of Instagram and Meta.

**[Download the iPhone IPA](https://github.com/MqMrMqR/Instagram-replica/releases/latest/download/Instagram-replica.ipa)** · [Run in Xcode](#try-it) · [Release notes](https://github.com/MqMrMqR/Instagram-replica/releases/latest) · [Help wanted](#help-wanted) · [Contributors](#contributors) · [MIT for code](#license)

## Demo

[![15-second demo of the floating dock, Notes map, post counts and account switching](Preview/Demo.webp)](https://github.com/MqMrMqR/Instagram-replica/releases/download/v1.0-build.9/Demo.mp4)

[15-second demo](https://github.com/MqMrMqR/Instagram-replica/releases/download/v1.0-build.9/Demo.mp4) · [iPhone tour with captions](https://github.com/MqMrMqR/Instagram-replica/releases/download/v1.0-build.9/iPhone-tour.mp4)

### Make an Instagram mockup offline

- **iOS Simulator** — [Open the SwiftUI project in Xcode](#try-it) and run it on a simulated iPhone with iOS 17 or later.
- **iPhone** — Sign the unsigned IPA with your own Apple development credentials before installing it. [Updating an existing installation?](#updating-on-iphone)

Use the built-in accounts or create a fake Instagram profile with fictional details. Browse Stories and Reels, add a Note to the offline map, and preview your profile in the iOS Simulator. Your changes stay on the device.

## Help wanted

**New to SwiftUI?** Try changing just the view counts in the first nine Explore tiles. Use the bundled demo, make the numbers stable across launches and share a screenshot. [Pick this task in #14](https://github.com/MqMrMqR/Instagram-replica/issues/14).

| Pick a task | What to try | Reference |
| --- | --- | --- |
| **First PR** · [#14 Demo content](https://github.com/MqMrMqR/Instagram-replica/issues/14) | Pick one screen. Shorten Story labels, vary adjacent avatars or change repeated view counts. | [Watch the sample data repeat](Preview/Explore.webp) |
| **Intermediate** · [#2 Large text in profile counts](https://github.com/MqMrMqR/Instagram-replica/issues/2) | Keep the count and override switch readable at accessibility sizes. | [Settings layout](InstagramLike/Screens/SettingsTools.swift) |
| **Advanced** · [#12 Explore albums](https://github.com/MqMrMqR/Instagram-replica/issues/12) | Help refine album paging and dismissal while keeping the tapped result in view. | [Explore grid](Preview/Explore.webp) |

Comment on a task to coordinate. A small draft PR is welcome. **Prefer testing?** Try [reproducing the Inbox header overlap](https://github.com/MqMrMqR/Instagram-replica/issues/8) and share your steps with demo data.

[Contribution guide](CONTRIBUTING.md) · [Good first issues](https://github.com/MqMrMqR/Instagram-replica/labels/good%20first%20issue) · [All open tasks](https://github.com/MqMrMqR/Instagram-replica/issues) · [Discussions](https://github.com/MqMrMqR/Instagram-replica/discussions)

## Screenshots

<p align="center">
  <img src="Preview/Home.png" width="30%" alt="Home feed with Stories and a floating tab bar">
  <img src="Preview/Inbox.png" width="30%" alt="Direct messages with Notes and the offline map">
  <img src="Preview/Profile.png" width="30%" alt="Local profile with follower counts and a post grid">
</p>

**Creator** · Search for `@_.wp1` on Instagram. The in-app profile uses a bundled photo and a static snapshot. Editing it here has no effect on the real account.

On a fresh install, the creator profile shows **16.8K followers** and follows **28 fictional profiles**. Eight sample conversations and five friends’ notes are included. Mentions open a local profile. No messages are sent outside the app.

## Updating on iPhone

1. Open **Settings → Backup → Export Backup** in the installed app and save the file outside the app. Keep it private.
2. Sign the new IPA with the same team and the same final bundle ID used for the installed copy. Some signing tools change the ID. Install over the existing app without deleting it.
3. Verify your accounts, posts and chats. If installation fails or a second icon appears, keep the original app and check the signing settings. Use **Import Backup** only if necessary.

### Restoring a backup

Open **Settings → Backup → Import Backup → Choose Backup File**. Select the exported JSON in Files. Check the filename and size before tapping **Restore Backup**. A restore replaces current data. **Cancel** leaves the current save untouched. Keep the app open until **Backup restored** appears. If the previous save was readable, **Recover Previous Save** can bring it back.

If the picker stays open or returns without a file, use the device folder instead.

1. Open **Import Backup** once to create **Replica Imports**.
2. In Files, copy the JSON to **On My iPhone → Instagram → Replica Imports**. If a signing tool renamed the app, look for that name and verify the subfolder.
3. Return to **Import Backup**, tap **Refresh Folder** if needed, select the filename in the list and confirm **Restore Backup**.

The app's Documents folder is visible in Files and Finder. Only place transfer copies there. Keep your original backup private and remove the transfer copy once you verify the restore. Active saves, imported media and the recovery checkpoint stay in Application Support.

## Try it

1. Open [InstagramLike.xcodeproj](InstagramLike.xcodeproj) on a Mac with Xcode. The project was checked with Xcode 26.5.
2. Select the **InstagramLike** scheme, choose an iPhone simulator running iOS 17 or later, and press Run. The home-screen label is **Instagram**.
3. Open **Profile → ☰** to customize the demo. Tap your display name to switch accounts, or use **Add Instagram** to create a local one. The app never asks for a password.

For a physical device, use your own development team and a unique bundle identifier in your local copy. Keep your signing settings out of shared changes. No third-party packages are required.

## Explore the UI

| Screen | Things to try |
| --- | --- |
| Home and Reels | Swipe between tabs, scroll to shrink the floating dock, open stories and play bundled videos. |
| Profile | Change the avatar, crop photos, edit post dates and captions, or create another local account. |
| Messages | Send a message to another saved profile, switch to it and reply. Try reactions, read receipts, folders and notes. |
| Notes map | Search for a city by name, enter coordinates such as `24.7, 46.7`, or tap the map to place a pin. |
| Creator dashboard | Tap the settings gear to edit simulated statistics and apply follower-based presets. |
| Settings | Search for controls, change profile counts, edit notes and conversations, import media or restore a backup. |

### Try two local accounts

Create a second profile under **Saved accounts**. New outgoing messages between saved profiles appear in both inboxes on this device. Open the recipient's thread to mark the message as seen. Existing chat history stays separate. Turn off **Local account sync** in either profile's chat controls to keep new messages local to one inbox. **Send as This Person** still simulates incoming messages.

Enable **Private account** in **Edit profile** to require approval for new followers. Switch to another profile and tap **Follow**. Switch back and open **Activity** to confirm or delete the request. Likes, comments and new follows also appear there. These controls simulate profile visibility on the same device. Anyone with access to the app can switch profiles.

Tabs remember their scroll positions for each profile during the current session. Opening Reel comments keeps the current clip visible above the panel. Pull the handle down to return to full screen. In a chat, swipe a message toward the center to reply. To go back, swipe right from the left edge or make a longer right swipe across empty space.

Press and hold a message to react, reply, copy or edit either side of a local conversation. **More → Edit time** changes its position in the thread. **Delete for you** removes only your copy. **Delete for everyone** also removes the linked copy in the other local profile, regardless of who sent the message. These actions only affect the demo on this device.

### Create a photo and video carousel

1. Tap **+** to open **New post**. Select **Reel** only when you want to create a Reel.
2. Select items from the grid or import several from **Photos** or **Files**. The numbers show selection order. Tap **Next** to edit the post. **Settings → Media library** uses the same grid, filters and search. Tap a thumbnail there to manage the item, or choose **Removed** to restore it.
3. In a new or existing post, tap **Reorder media** and drag the handles. The first item becomes the cover. You can also use the arrows beside any item to move it or make it the cover. Tap **Done** and save the post.

### Show or hide the profile note

Tap the blue wave next to the profile menu to hide the note above your photo. Tap again to bring it back. This preference applies to the selected profile and survives backup and restore. The note stays available in Messages and on the Notes map.

### Post order and refresh

Open **Post options → Edit post** and change **Published On** to move a post in the timeline. **Custom Text** changes the label only. Home and the profile grid show the newest post first, followed by undated posts in their original order. Pins and manual arrangements take priority on the grid. To remove both, choose **Edit profile → Reorder grid → Reset order** and save.

Pull down at the top of a feed to refresh the local view and retry media. No network connection is required. You can view a saved account’s own note from its profile and reply from the account you’re using. Conversations and map pins stay separate.

## Profile counts

Open **Profile → ☰ → Profile counts**. Each value is independent. Automatic counts change when you publish or delete a post, follow or unfollow someone, or change the local follower list. A carousel counts once. Stories and highlights alone do not count as posts.

Demo and imported totals can include activity outside the local lists. For example, starting at 16,800 followers and adding one gives 16,801. The compact profile may still show 16.8K. Settings shows the exact total. Select **Use local records only** to remove the starting difference for one count.

Turn on **Override** to freeze a number. Type an integer or a compact value such as `16.8K`. Turn it off to reveal the updated automatic total. Tap **Save** and check the confirmation. You can also edit counts from **Edit profile**.

## Import your own profile

Open **Profile → ☰ → Create or import account → Fill from Instagram**. For a saved account, switch to it and choose **Saved accounts → Update my profile from Instagram → Fill from Instagram**. Review the preview, tap **Use these details**, correct any mistakes and save. This copies a snapshot. It does not sync future Instagram activity or write back to Instagram.

- **Screenshot** · Pick a full, upright English profile screenshot with all three counts visible. Apple Vision reads the text on device and crops the avatar. Check similar-looking letters, rounded counts, bio lines and any note overlapping the picture.
- **Personal export** · In Instagram's Accounts Center, open **Your information and permissions → Export your information**. Request JSON for all time and include profile information, followers, following and posts. Unzip it in Files, then choose the folder. You can select `personal_information.json` alone for basic fields. Only included files and supported fields are read. Missing or partial lists can produce incomplete totals.
- **Professional account** · An optional [Instagram Login](https://www.postman.com/meta/instagram/documentation/6yqw8pt/instagram-api) connector is available for Creator and Business accounts. It requires your own backend. The app does not look up personal accounts by username alone.

### Optional Instagram Login setup

Skip this section for the offline demo, screenshots and JSON imports. The included [development bridge](Scripts/profile_bridge.py) is a single-process example. Its flow has been tested with synthetic profile data. A live Meta integration needs separate testing with your own app.

1. In Meta for Developers, configure Instagram API with Instagram Login. Enable `instagram_business_basic` and grant your professional test account access to the app. Register the exact HTTPS redirect URI `https://your-domain.example/oauth/callback`.
2. On your server set `PUBLIC_ORIGIN` to your own HTTPS origin without a path, `INSTAGRAM_APP_ID` to the Instagram app ID, `INSTAGRAM_APP_SECRET` via your server's secret manager and `INSTAGRAM_GRAPH_VERSION` to the supported version selected in your Meta app (format `vNN.N`). Keep the secret out of Xcode and Git.
3. Run `python3 Scripts/profile_bridge.py`. Route `/v1/instagram/` and `/oauth/callback` through your HTTPS reverse proxy to the same loopback process on port 8765 (or `PORT`). Disable logging of callback query strings, request bodies and authorization headers. Restrict access to your test users. Review Meta's access requirements before making the service public.
4. In **Connect a professional account**, enter only your HTTPS origin and tap **Continue with Instagram**. Check the app and requested permission on Instagram's page. The server exchanges the code, reads available profile fields and redirects to the app with a single-use ticket valid for 60 seconds. The app can download the avatar from Instagram's media CDN. No Meta token is saved in the iPhone backup. Available fields depend on API version and access.

## Data and privacy

- The app ships with seven demo photos, two short videos and local example profiles. Search and profile images use the local directory. Only the optional professional import contacts a profile service. No server address or developer credentials are bundled. There is no analytics SDK or live post delivery.
- The map uses [bundled Natural Earth data](ASSET_SOURCES.md#offline-map). It has city search and manual pins without location permission or online street search.
- **Settings → Import connections** lets you choose follower or following JSON files. No personal exports are included.
- Backups can contain messages, media, account information and manually selected locations. Treat them as private. Integrity checks do not encrypt backups.
- Opening a web link that you add can launch the system browser. Photos and Files use the system pickers.

## Contribute

**First pull request? Welcome!** If you spot a detail that feels off, a small fix is a great place to start. [Report a bug or suggest an idea](https://github.com/MqMrMqR/Instagram-replica/issues/new/choose) or [open a pull request](https://github.com/MqMrMqR/Instagram-replica/compare) directly.

Pick a starter task and comment on the issue so other contributors know who is working on it.

| Task | Where to start |
| --- | --- |
| [Check the floating dock with VoiceOver](https://github.com/MqMrMqR/Instagram-replica/issues/1) | `FloatingTabBar` in `App/RootView.swift` |
| [Make profile counts readable with large text](https://github.com/MqMrMqR/Instagram-replica/issues/2) | `ProfileCountRows` in `Screens/SettingsTools.swift` |
| [Test a partial JSON export](https://github.com/MqMrMqR/Instagram-replica/issues/3) | `Tests/OfflineTests.swift` |

If this project helped you learn SwiftUI, a star makes it easier for others to find. Bug reports with a device model, iOS version and steps to reproduce are welcome too.

**AI-assisted contributions are welcome.** Feel free to use AI for code, tests, design ideas or documentation. Review the changes yourself and tell us what you tested. Keep private conversations, signing credentials and personal exports out of prompts and commits.

Fork the repo, make a focused change on a branch and open a PR against `main`. Include a before-and-after screenshot for visual changes if you can. Draft PRs are welcome if you want feedback along the way.

### Weekly challenges

Try one interaction each week. Start any time, check the issue for existing work and share a short recording or a test result there. If a fix has landed, try to reproduce the original problem on another screen size.

| Week | Challenge | How to check it |
| --- | --- | --- |
| 1 | [Give Explore more variety](https://github.com/MqMrMqR/Instagram-replica/issues/14) | Compare the first nine tiles before and after a relaunch. |
| 2 | [Keep Inbox filters in reach](https://github.com/MqMrMqR/Instagram-replica/issues/11) | Scroll down, switch folders and return to the top. Watch for jumps. |
| 3 | [Keep a Reel playing](https://github.com/MqMrMqR/Instagram-replica/issues/10) | Open comments mid-clip. Check playback, mute and pause after dismissal. |
| 4 | [Find Map with a full Notes row](https://github.com/MqMrMqR/Instagram-replica/issues/13) | Try zero, one and six Notes on a small iPhone with VoiceOver. |

## Contributors

Created and maintained by [Ethan (@MqMrMqR)](https://github.com/MqMrMqR). Thank you to everyone who tests a gesture, describes a barrier, improves documentation or submits a patch.

[See everyone with merged commits](https://github.com/MqMrMqR/Instagram-replica/graphs/contributors) · [Follow the work in pull requests](https://github.com/MqMrMqR/Instagram-replica/pulls)

Credit testers and designers in the relevant PR with their permission. A reproduction or a clear explanation of a confusing interaction is a contribution too.

[How to contribute](CONTRIBUTING.md) · [Code of conduct](CODE_OF_CONDUCT.md) · [Accessibility](ACCESSIBILITY.md) · [Private security reports](SECURITY.md)

## Check a clean checkout

Run these commands from the repository root before opening the project or changing signing settings.

```sh
xcrun python3 Scripts/check_public.py
sh Scripts/test.sh
xcodebuild -project InstagramLike.xcodeproj -scheme InstagramLike \
  -configuration Release -destination 'generic/platform=iOS' \
  CODE_SIGNING_ALLOWED=NO build
```

The first check reviews the file set and selected settings. It does not inspect a repository’s history or the GitHub account used to publish it. The test script checks counts, profile exports, map placement, city search, note handling, crop geometry and the optional sign-in flow with a synthetic profile.

To generate and verify an **unsigned** iPhone package with the example bundle identifier, use a new output path.

```sh
xcrun python3 Scripts/package_ipa.py build ../Instagram-replica.ipa
xcrun python3 Scripts/package_ipa.py check ../Instagram-replica.ipa
```

## License

The [MIT License](LICENSE) covers the original source code, including the Swift app, scripts and tests. Keep the copyright and license notices with copies or substantial portions of the code.

**Images, photos, screenshots, videos, logos, icons, wordmarks and other artwork are excluded.** The code license grants no trademark rights. See [Asset sources](ASSET_SOURCES.md) for the terms and credits for media, branding and map data. Before distributing a fork or an IPA, check your rights to each asset or replace it with one you can use.

This independent educational project is unaffiliated with Instagram and Meta. Neither company endorses or sponsors it.
