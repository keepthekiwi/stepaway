# StepAway

**Leave your Mac. Your agents keep working.**

[Website](https://keepthekiwi.github.io/stepaway/) | [Download](https://github.com/keepthekiwi/stepaway/releases/latest) | [Deutsch](README.de.md)

Agents, builds and exports only keep running while your Mac is awake. But an awake Mac shows everything to anyone walking past, and anyone can sit down and use it. StepAway is for that gap: it turns your screens black, keeps your Mac awake and watches over it until you are back.

## How it works

- **Leave:** press ⌃⌥⌘G, or click the eye in the menu bar and choose Activate Now. All screens turn black, your programs keep running.
- **Someone comes close:** the built-in camera takes a photo, up to three per visit. It looks for people, not for movement.
- **Someone presses a key:** a wrong key or a click takes a photo, at most one every 3 seconds. The second wrong key locks your Mac. Then you have to unlock it as usual. Your Mac still stays awake.
- **Come back:** press your key three times quickly, with no more than 2 seconds between presses. The default key is G. **Pick your own letter in the menu**, because everyone can read the G here.

Wrong keys in the first 2 seconds are ignored, so you don’t lock yourself out while still typing. The camera is usually ready within 10 seconds. Your own return may be photographed, too.

## What it can’t do

- **It is not a lock from the start.** Until the second wrong key, your Mac is only covered. Anyone who knows your letter gets in, and a program already running on your Mac can quit StepAway. For anything truly sensitive, use the macOS lock screen (⌃⌘Q).
- **Agents that use your screen see black.** Work in the terminal, in editors and in the background goes on. Full-screen screenshots show black. Apps with permission can still capture single windows. Tools that type or click for you trigger photos and can lock your Mac.
- **Leave the lid open and plug it in.** With the lid closed or on battery, your Mac can fall asleep. The display and the camera stay on and use power.
- **The camera can miss someone** in the dark, from the side or when it is covered. Its green light is on the whole time.
- **You photograph other people.** Depending on where you are, you may have to tell them or may not be allowed to. You can turn the photos off in the menu.

## Requirements

- A Mac with macOS 15 (Sequoia) or later. Tested on macOS 27 with Apple silicon.
- For photos: the built-in camera of a MacBook or iMac. Everything else works without one.
- The download also contains a version for Intel Macs. It has not been tested.
- To build it yourself: Xcode 26 or later (Swift 6.2).

## Install

1. Download `StepAway.zip` from the [latest release](https://github.com/keepthekiwi/stepaway/releases/latest), unzip it and move StepAway to your Applications folder.
2. Open it. macOS will say that it can’t check the app. Click “Done”.
3. Within about an hour, open System Settings > Privacy & Security, scroll down and click “Open Anyway”. Confirm and enter your login password.
4. Click the eye in the menu bar, choose “Take a Test Photo” and allow the camera. macOS asks again after every update.

The warning appears because StepAway has no Apple Developer ID and is not notarized by Apple. That would take a paid developer account. Only open it if you trust the source, or build it yourself:

```bash
git clone https://github.com/keepthekiwi/stepaway.git
cd stepaway
scripts/install.sh
```

`scripts/uninstall.sh` uninstalls the app you built. Your photos stay.

## Privacy

There is no account, no tracking, no update check and no code that goes online. People are detected on your Mac with Apple’s Vision framework. Photos are in `~/Pictures/StepAway`, readable only by your user account, and StepAway deletes them after 10 days, without the Trash. It checks for old photos at launch and every 6 hours while it’s running. To keep a photo, rename it or move it to another folder. If iCloud or a backup includes that folder, the photos go there too.

StepAway does not run in the macOS app sandbox. It uses the hardened runtime, and the camera is its only entitlement.

## For developers

Swift and AppKit, no dependencies. `swift test` runs the tests. Code comments are in German. To lock the Mac, StepAway calls `SACLockScreenImmediate` from Apple’s private `login.framework`, because there is no public function for it. A macOS update could break that. If your Mac can’t be locked, StepAway turns the display off, the screens stay black and it tells you when you’re back. If another app keeps the keyboard for more than 5 seconds, StepAway locks your Mac to be safe.

`open -a StepAway --args -activate YES` starts it and turns the screens black right away, if it is not running yet.

## Say thanks

StepAway costs nothing, and you don’t owe anything for it. If it gives you a relaxed coffee break and you feel like it, you can [treat me to a coffee](https://paypal.me/keepthekiwi) through PayPal. A star here on GitHub makes me happy too. The app is the same for everyone. It is a personal thank-you.

## License

Copyright (C) 2026 keepthekiwi

[GPL-3.0](LICENSE). You may use, study, change and share StepAway. If you share it, changed or not, its source code has to be available under the same license. It comes without warranty, as far as the law allows.
