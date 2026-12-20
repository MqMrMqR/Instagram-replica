# Security policy

## Reporting a vulnerability

[Report a vulnerability privately on GitHub](https://github.com/MqMrMqR/Instagram-replica/security/advisories/new). You can also open **Security → Advisories → Report a vulnerability**. Keep sensitive details out of public issues, discussions and pull requests.

Please include the affected commit or build, iOS version, the smallest steps that reproduce the problem, the observed impact and any proposed fix. Use only synthetic profiles and data you control. Remove tokens, private keys, credentials, signing files, real messages and personal exports from all examples and logs.

The maintainer will use the private report to clarify the impact, discuss a fix and coordinate disclosure. Please wait for that discussion before publishing technical details.

## Scope

Report problems in the current `main` branch or the [latest release](https://github.com/MqMrMqR/Instagram-replica/releases/latest), including local storage, file imports, backup handling, packaging and the optional development bridge. For an older build, include its version and whether the behavior also occurs on the latest build. Historical releases have no separate maintenance branch.

The demo simulates several profiles inside one app installation. They share the same device storage. Use fictional data for testing. Backups can contain readable conversations, media and map pins. Keep them private.

For a visual mismatch or a problem reproducible solely with bundled sample content and no sensitive impact, use the [bug report form](https://github.com/MqMrMqR/Instagram-replica/issues/new?template=bug.yml).
