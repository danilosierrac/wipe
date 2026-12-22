# Wipe

Puts your Mac's keys to sleep while you clean them. [See how it works](https://danilosierrac.github.io/wipe/).

![The lock screen: a sleeping keyboard with the unlock keys lit](docs/lock.png)

1. Click **Lock keyboard**. The screen goes black, which also makes dust easy to see.
2. Wipe away. Key presses go nowhere.
3. Hold <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>⌘</kbd> and tap <kbd>U</kbd> to wake them, or click **Unlock with the mouse**.

Cleaning the screen too? Click the moon key in the corner and everything goes black except that key. Click it again to bring the screen back.

The mouse and trackpad stay on. The keyboard also unlocks by itself when the Mac sleeps or shows the login screen. The power button and Touch ID are handled by macOS, so Wipe cannot block them.

## Install

Download [Wipe.zip](https://github.com/danilosierrac/wipe/releases/latest/download/Wipe.zip), unzip it and move Wipe to Applications. It needs macOS 14 or later and runs on Apple silicon and Intel.

The download is not notarised by Apple yet, so macOS blocks it the first time. Try to open Wipe once, then go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway**. You can also build it yourself, as below.

Wipe asks for Accessibility access, because macOS requires it for any app that blocks keys. It saves nothing and never goes online.

## Build

```sh
./build.sh
```

This needs Xcode's command line tools. It runs the tests, then builds and signs `Wipe.app`. `./release.sh` makes a notarised download and needs a Developer ID certificate.

## Credits

Made by [Danilo Sierra](https://github.com/danilosierrac).

The font is [Allo](https://allo.joshpuckett.me/) by [Josh Puckett](https://joshpuckett.me). Thank you, Josh!

## Licence

The code is [MIT](LICENSE). Allo is under the [SIL Open Font License](Fonts/Allo-OFL.txt).
