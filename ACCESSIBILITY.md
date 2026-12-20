# Accessibility

Our goal is for people to navigate the demo, understand its content and complete common tasks with their preferred iPhone settings. Accessibility improvements take priority when a visual reference makes an action harder to use.

## Environment and known gaps

The demo targets iPhone on iOS 17 and later. It can run in Xcode Simulator with bundled examples. A full accessibility audit across devices and assistive technologies is still pending.

- The floating dock supplies labels and a selected state. Its focus order and spoken feedback in both sizes [need testing with VoiceOver](https://github.com/MqMrMqR/Instagram-replica/issues/1).
- [Profile count controls](https://github.com/MqMrMqR/Instagram-replica/issues/2) may run out of room with long values and larger accessibility text.
- Some navigation transitions respect Reduce Motion. Please flag any remaining disorienting transitions, especially while switching profiles or opening sheets.

## Try a quick check

1. Turn on VoiceOver. Move through the five tabs, scroll the feed, then repeat with the compact dock. Listen for duplicated names or an incorrect selection.
2. Choose the largest accessibility text size. Open **Profile → Settings → Profile counts** on a small screen and try editing an eight-digit value.
3. Enable Reduce Motion. Open and close a sheet and switch profiles. Verify that focus returns to a useful control.

[Report an accessibility barrier](https://github.com/MqMrMqR/Instagram-replica/issues/new?template=accessibility.yml) with the screen, intended action and what happened. Device, iOS version and relevant settings help. Text alone is welcome. Please omit personal information and medical history.
