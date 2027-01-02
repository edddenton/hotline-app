# Hotline handover docs

These notes are for the owner, and for anyone who later has to use, support, or publish Hotline without the original bot.

Start with the guide that matches the job:

| Guide | Who it is for | What it covers |
| --- | --- | --- |
| [OWNERS_GUIDE.md](OWNERS_GUIDE.md) | The owner | What the app does, install, sign-in, library, cache, likes, splash, offline use, Diagnostics |
| [LIKES_TAGS_AND_TASTE.md](LIKES_TAGS_AND_TASTE.md) | Anyone reading likes | Likes and tags files, tag meanings, merge rules, and the taste profile |
| [PUBLISHING_GUIDE.md](PUBLISHING_GUIDE.md) | Anyone building an issue | Kit build, file names, MEGA upload, likes and settings files |
| [RELEASE_GUIDE.md](RELEASE_GUIDE.md) | Anyone shipping an app update | Version bump, tag, GitHub Actions, checks |
| [V1_TEST_CHECKLIST.md](V1_TEST_CHECKLIST.md) | The owner | Final 1.0 acceptance checks on the phone and the Windows PC |
| [V1_1_TEST_CHECKLIST.md](V1_1_TEST_CHECKLIST.md) | The owner | 1.1 checks for the like color, tags, and taste profile |
| [V1_2_TEST_CHECKLIST.md](V1_2_TEST_CHECKLIST.md) | The owner | 1.2 checks for Blind Pick ratings and the Callback pick cap |
| [KEYS_AND_ACCOUNTS.md](KEYS_AND_ACCOUNTS.md) | The owner | Accounts and secrets the owner must hold. Names only, never values |
| [TROUBLESHOOTING.md](TROUBLESHOOTING.md) | Owner or helper | Error messages, Diagnostics, past bugs and fixes |
| [TECHNICAL_REFERENCE.md](TECHNICAL_REFERENCE.md) | A developer | Architecture, MEGA client, file formats, local rebuild |

The older short note `docs/publishing.md` is kept for history. Use `PUBLISHING_GUIDE.md` for current publishing steps.

The kit itself is documented in `kit/SETUP-AND-USAGE.md`. The publishing guide is the Hotline-specific path: build, name, and upload.
