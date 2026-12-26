# StepAway

**Your Mac keeps working while you’re away.**

[Website](https://keepthekiwi.github.io/stepaway/) | [Download](https://github.com/keepthekiwi/stepaway/releases/latest) | [Deutsch](README.de.md)

StepAway keeps your Mac awake and turns all your screens black, so your apps and agents can keep running. If the camera spots someone, StepAway takes a photo.

## How it works

![Animation: a Mac turns black and keeps working while its owner is away. Someone comes close, and the camera takes a photo. When that person types, the Mac locks. The owner comes back, enters the password, and the job is done.](docs/img/how-it-works-animation.webp)

- **Turn it on.** Click the eye in the menu bar and choose “Activate Now.”
- **Someone comes by.** StepAway uses the built-in camera to spot people and take up to three photos per visit. That can include you when you come back.
- **Someone types.** The first wrong keypress or a click triggers a photo. StepAway can take these photos even after the first three, up to one every 3 seconds. A second wrong keypress locks your Mac. It stays awake, and you unlock it with your password as usual.
- **When you get back.** If the Mac is still unlocked, press your letter three times, with no more than 2 seconds between presses. It starts out set to G. Pick your own letter in the menu so others won’t know it.

When someone comes closer, an eye opens on the black screen and follows them, turning red if they get very close. A message appears for a few seconds when they stand in front of the Mac, and both the eye and the message also appear if someone types, clicks or moves the mouse. When they walk away, the screen goes black again. You can change the default message “Go away, let me work in peace.” in Settings…

Wrong keys only start counting 2 seconds after you turn it on. The camera is usually ready within 10 seconds.

## Good to know

- Until the second wrong keypress, your screens are black and your Mac is still unlocked. Anyone who knows your letter can get in. An app that’s already running can quit StepAway. If you have something sensitive open, use the macOS lock screen.
- Agents that rely on the screen see black. Terminal tasks, editors, and background jobs keep running. Whole-screen screenshots come out black. Apps with screen recording permission can still capture individual windows. Tools that type or click can trigger photos and lock your Mac.
- A MacBook may fall asleep when it’s closed or on battery. Black screens still draw power, and so does the camera.
- The camera can miss people in low light, off to one side, or if the lens is covered. Its green light is on whenever the camera is running.
- Depending on where you are, you may need to tell people you’re taking their photos, or it may be against the rules. You can turn photos off in the menu.

## Requirements

- macOS 15 (Sequoia) or later. Tested on macOS 27 with Apple silicon.
- For photos, you’ll need a MacBook or iMac with a built-in camera. Everything else works without a camera.
- The download includes an untested version for Intel Macs.
- To build it yourself, you’ll need Xcode 26 or later (Swift 6.2).

## Install

1. Get `StepAway.zip` from the [latest release](https://github.com/keepthekiwi/stepaway/releases/latest), unzip it, and drag the app into Applications.
2. Open the app and click “Done” when the macOS warning appears.
3. Within about an hour, go to System Settings > Privacy & Security. Scroll down, click “Open Anyway,” confirm, and enter your Mac password.
4. Click “Later” in the first window. Click the eye in the menu bar and choose “Take a Test Photo.” Allow camera access. macOS asks again after each update.

Apple hasn’t checked this app. StepAway has no Apple Developer ID, and Apple hasn’t notarized it. That would require a paid developer account. Open it only if you trust where it came from. You can also read the code and build it yourself.

```bash
git clone https://github.com/keepthekiwi/stepaway.git
cd stepaway
scripts/install.sh
```

`scripts/uninstall.sh` removes the app you built and leaves your photos in place.

## Privacy

StepAway never goes online. There’s no account, tracking, or update check. It uses Apple’s Vision framework to spot people right on your Mac.

By default, StepAway saves photos to `~/Pictures/StepAway` (Pictures > StepAway in Finder), where only your user account can read them. In Settings… you can change the folder and choose how long to keep photos (1 to 10 days, 10 by default). At launch and every 6 hours while it’s running, StepAway deletes photos that are at least that old without moving them to the Trash. To keep a photo, rename it or move it to another folder. If iCloud or a backup includes the folder, it can copy the photos too.

StepAway runs outside the macOS app sandbox. It uses the hardened runtime, and camera access is its only entitlement.

## For developers

StepAway uses Swift and AppKit and has no dependencies. Run the tests with `swift test`. The code comments are in German.

To lock the Mac, StepAway calls `SACLockScreenImmediate` from Apple’s private `login.framework`. There’s no public function for this, and a macOS update could break it. If locking fails, StepAway tries to turn the display off. The screens usually stay black, and StepAway tells you what happened when you get back.

If another app holds the keyboard for more than 5 seconds, StepAway tries to lock the Mac. If that fails, StepAway uncovers the screens so you can use the Mac again. The Mac stays unlocked.

`open -a StepAway --args -activate YES` starts StepAway with black screens if the app isn’t already running.

## Say thanks

StepAway is free for everyone. If you find it useful, I’d appreciate a star on GitHub or [a coffee through PayPal](https://paypal.me/keepthekiwi).

## License

Copyright (C) 2026 keepthekiwi

[GPL-3.0](LICENSE). You can use StepAway, read the code, make changes, and share it. If you share it, make the source available under the same license. There’s no warranty, as far as the law allows.
