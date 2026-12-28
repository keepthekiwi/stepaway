# StepAway

**Your Mac keeps working while you’re away.**

[Website](https://keepthekiwi.github.io/stepaway/) | [Download](https://github.com/keepthekiwi/stepaway/releases/latest) | [Deutsch](README.de.md)

StepAway keeps your Mac awake and turns all your screens black, so your apps and agents can keep running. If the camera spots someone, StepAway takes a photo.

## How it works

![Animation: a Mac turns black and keeps working while its owner is away. Someone comes close, and the camera takes a photo. When that person types, the Mac locks. The owner comes back, enters the password, and the job is done.](docs/img/how-it-works-animation.webp)

- **Turn it on.** Click the eye in the menu bar. Right-click it to open the menu. When there’s nothing to show, your MacBook’s backlight turns all the way off and comes right back on when someone comes close or touches your Mac. External monitors go black with their backlights still on, your windows stay put, and your Mac keeps working. To give you time to step away, StepAway waits 30 seconds by default before taking any automatic photos, even if someone presses a key or clicks. If you stay longer, it won’t photograph people nearby until the camera has seen nobody at the Mac for 10 seconds. You can change the wait in Settings, and the second wrong keypress still locks your Mac.
- **Someone comes by.** StepAway uses the built-in camera to spot people and take up to three photos per visit, then one a minute if they stay.
- **Someone types.** The first wrong keypress or a click triggers a photo. StepAway can take these photos even after the first three, up to one every 3 seconds. A second wrong keypress locks your Mac. It stays awake, and you unlock it with your password as usual.
- **When you get back.** If the Mac is still unlocked, press your letter three times, with no more than 2 seconds between presses. It starts out set to G. Pick your own letter in the menu so others won’t know it. When you unlock, StepAway deletes automatic photos from the previous 15 seconds before they can reach Telegram. If you never left after turning it on, it deletes all automatic photos on your Mac and shows no summary. Automatic photos wait 15 seconds before sending, but if wrong keys lock your Mac, the photos taken before it locked are kept and sent right away. You can turn this off in Settings, and photos you request with “Photo” work as usual.
- **Get photos on Telegram.** To get every new photo or ask for one by sending “Photo” to your own bot, open Settings and click “How to”. You can turn on either option on its own. It also works when the screen isn’t black, as long as StepAway is running and your Mac is awake and online.
- **Sound an alarm from Telegram.** Turn on “Sound a loud alarm when I send ‘Alarm’” in Settings, then send “Alarm” to your bot. Your Mac plays a siren at full volume for 10 seconds. It comes from the built-in speakers, even if the sound is off or headphones are connected. Afterward, the volume goes back to where it was.
- **Send a short warning.** Turn on “Sound a loud beep when I send ‘Beep’” in Settings, then send “Beep” to your bot. Your Mac beeps once for 1 second, just as loud as the alarm.
- **See all the words.** Send “Help” to your bot to get every word you’ve turned on, with a short description. You get the same list when you send something the bot doesn’t know. Tap /photo, /beep, or /alarm in the list to send it.

When someone comes closer, an eye opens on the black screen and follows them. When they come closer still, a message appears for a few seconds, and the eye turns red if they get very close. The eye and the message also appear if someone types, clicks or moves the mouse. When they walk away, the screen goes black again. In Settings, you can change the default message “Go away, let me work in peace.” or turn it off.

When it’s very dark, the screens stay dimly lit so the camera can see. If something moves, they get brighter for a few seconds. In the dark, the screens get brighter as someone comes closer and flash white for the photo so you can see who it is. After each photo, small ripples appear around the camera.

While your Mac is plugged in, the camera runs the whole time. On battery, StepAway adjusts automatically: above 50%, the camera stays on but checks less often, and from 21% to 50% it takes a quick look about every 30 seconds. At 20% or less, it only turns on when someone uses the mouse or keyboard. The camera stays on while someone is in view, but at 50% or less it can miss someone who walks by without touching anything.

In Settings, you can leave the camera on as usual, with automatic power saving on battery, or choose Power Saver under Camera. You can also find Power Saver by right-clicking the eye. In this mode, a key press, click, or mouse movement turns the camera on and takes a photo right away. The eye, message, and follow-up photos work as usual. After 1, 2, or 3 minutes with no one in view and no mouse or keyboard activity, the camera turns off. While it’s off, it won’t photograph anyone who just walks by or looks at your screen.

Under “Range” in Settings, StepAway defaults to Room mode (70%), so it reacts even when someone is a few steps away. In Close-up mode (30%), it takes photos and shows the eye only when someone comes within about a meter of your Mac. In Custom mode, set the sensitivity from 10% to 100%: the higher you go, the farther away it reacts, and the animated waves show the range in any mode. Key presses, clicks, and mouse movements work the same in all three modes. Right-click the eye to choose a mode and turn Telegram photo sending on or off.

Wrong keys and clicks only start counting 2 seconds after you turn it on. The camera is usually ready within 10 seconds.

## Good to know

- Until the second wrong keypress, your screens are black and your Mac is still unlocked. Anyone who knows your letter can get in. An app that’s already running can quit StepAway. If you have something sensitive open, use the macOS lock screen.
- Agents that rely on the screen see black. Terminal tasks, editors, and background jobs keep running. Whole-screen screenshots come out black. Apps with screen recording permission can still capture individual windows. Tools that type or click can trigger photos and lock your Mac.
- A MacBook may fall asleep when it’s closed or on battery. Black screens still draw power, and so does the camera.
- The camera can miss people in low light, off to one side, or if the lens is covered. Its green light is on whenever the camera is running.
- Depending on where you are, you may need to tell people you’re taking their photos, or it may be against the rules. You can turn photos off in Settings. Telegram photo requests have their own switch there.

## Requirements

- macOS 15 (Sequoia) or later. Tested on macOS 27 with Apple silicon.
- For photos, you’ll need a MacBook or iMac with a built-in camera. Everything else works without a camera.
- The download includes an untested version for Intel Macs.
- To build it yourself, you’ll need Xcode 26 or later (Swift 6.2).

## Install

1. Get `StepAway.zip` from the [latest release](https://github.com/keepthekiwi/stepaway/releases/latest), unzip it, and drag the app into Applications.
2. Open the app and click “Done” when the macOS warning appears.
3. Within about an hour, go to System Settings > Privacy & Security. Scroll down, click “Open Anyway,” confirm, and enter your Mac password.
4. Click “Later” in the first window. Right-click the eye in the menu bar, choose “Settings,” and click “Take a Test Photo.” Allow camera access. macOS asks again after each update.

Apple hasn’t checked this app. StepAway has no Apple Developer ID, and Apple hasn’t notarized it. That would require a paid developer account. Open it only if you trust where it came from. You can also read the code and build it yourself.

```bash
git clone https://github.com/keepthekiwi/stepaway.git
cd stepaway
scripts/install.sh
```

`scripts/uninstall.sh` removes the app you built and your Telegram token. Your photos stay.

## Privacy

Telegram is off by default. Without Telegram, StepAway never goes online. With photo requests, the beep, or the alarm on, StepAway keeps checking Telegram for new messages. With all three off, it only connects when you click “Connect” or it sends a photo. There’s no StepAway account, tracking, or update check. It uses Apple’s Vision framework to spot people right on your Mac.

By default, StepAway saves photos to `~/Pictures/StepAway` (Pictures > StepAway in Finder), where only your user account can read them. In Settings you can change the folder and choose how long to keep photos (1 to 10 days, 10 by default). At launch and every 6 hours while it’s running, StepAway deletes photos that are at least that old without moving them to the Trash. To keep a photo, rename it or move it to another folder. If iCloud or a backup includes the folder, it can copy the photos too.

Photos you send are also stored by Telegram and appear in your chat with the bot, which isn’t end-to-end encrypted. When StepAway deletes a photo from your Mac, it stays in the chat until you delete it there. StepAway stores the token only on your Mac in `~/Library/Application Support/StepAway/telegram.json`, unencrypted and readable only by your user account. To remove it, clear the field and click “Save”. If you’re offline, StepAway keeps trying for up to a day while it’s running. When photo requests are on, anyone with access to your Telegram account can ask for a photo. The same goes for the beep and the alarm. StepAway only responds to requests from the connected chat and ignores messages from other people.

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
