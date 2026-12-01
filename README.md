<p align="center"><img src="assets/logo.svg" width="128" height="128" alt="Pling logo"></p>

<h1 align="center">Pling</h1>

<p align="center">Give each app's notifications their own sound, on Mac and Windows.</p>

Pling plays a sound of your choice the moment a notification appears from an app you picked: Discord, Slack, Teams, WhatsApp, Mail or any other app that shows notifications. Each app can have its own sound. Pick one of its built-in sounds, download more free ones, or use any MP3, WAV or M4A from your computer. Everything happens on your computer: it's open source and small enough to read in a few minutes.

## What Pling does and doesn't touch

- **Looks only at notification popups.** On Mac, Pling watches macOS Notification Center through Accessibility permission. On Windows, it looks at notification popups through Windows UI Automation. It doesn't look at other windows, read your typing, or control anything.
- **Checks one thing: is this notification from one of your apps?** When a popup appears, Pling reads its text in memory to see which app sent it. If it's one you picked, it plays that app's sound. The text is never saved, logged or sent anywhere.
- **Reads no other files** on your computer, except the sound files in its own folder.
- **Uses the internet for one thing only:** when you click **Get** on a free sound, it downloads that file from this repository. The part that watches notifications never connects to the internet.
- **Writes only to its own folder:** your settings, your sounds and a log line each time it plays a sound.

You don't have to take my word for it. Read [`watcher/main.swift`](watcher/main.swift), [`app/PlingApp.swift`](app/PlingApp.swift) and [`windows/Pling.ps1`](windows/Pling.ps1).

## Don't trust me? Build it yourself

That's the point. There's no download and no prebuilt app: the install scripts build Pling on your own computer from the code in this repo. You're welcome to fork or copy it and change anything you like (MIT license).

## Mac

Needs macOS 13 or later and the Xcode Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/fffreire/pling.git
cd pling
./install.sh
```

This installs two parts and starts both at login:

- **Pling** (`/Applications/Pling.app`): the menu bar icon where you pick your sound. It needs no permissions.
- **pling-watcher** (`~/Library/Application Support/Pling/pling-watcher`): the small background program that spots notifications from your apps and plays their sounds. It has no window.

Then:

1. **Allow pling-watcher to see notifications.** It asks on first start: click **Open System Settings** and switch on **pling-watcher**. If no prompt appears, open **System Settings → Privacy & Security → Accessibility**, click **+**, wait for the file picker, press **Cmd + Shift + G**, paste `~/Library/Application Support/Pling/pling-watcher`, press **Return**, click **Open**, and switch it on. If the picker doesn't appear, quit System Settings and try again.
2. **Turn off each app's own sound** so you don't hear two. Open **System Settings → Notifications → <app>**, switch off **Play sound for notification**, and keep the style on **Banners** or **Alerts**. Some apps also have a sound setting of their own (in Discord: **User Settings → Notifications → Sounds → Message**).

Open **Pling** from Applications (or click its icon in the menu bar). Under **Apps**, click **Add app…** and pick any app from Applications, then click it and choose its sound below. Discord is there to start with; remove any app with ✕. You can also add your own sounds, get free ones, set the volume, or pause Pling. On MacBooks with a notch, a crowded menu bar can hide the icon, so opening it from Applications always works.

### Updating

`./install.sh` rebuilds both parts. macOS treats a rebuilt pling-watcher as a new program, so afterwards remove it from **Accessibility** with **−** and add it again. To update only the menu bar app, run `./install.sh --app-only`; that keeps the permission.

### Uninstall

```sh
./uninstall.sh
```

Then remove **pling-watcher** from the Accessibility list.

## Windows

> **Not yet tested on a Windows PC.** The Windows version is written and syntax-checked, but nobody has run it on Windows yet. If you try it, please open an issue saying whether it worked.

Needs Windows 10 or 11. Pling for Windows is a single PowerShell script, so there's nothing to compile.

```powershell
git clone https://github.com/fffreire/pling.git
cd pling
powershell -ExecutionPolicy Bypass -File windows\install.ps1
```

This copies Pling to `%LOCALAPPDATA%\Pling`, starts it, and adds it to your Startup folder. Right-click the Pling icon in the system tray. Under **Apps**, choose **Add app…** and type the app's name exactly as it appears on its notifications (for example `Slack`), then pick its sound from that app's submenu. **Default sound** is used by apps you haven't given a sound. You can also add your own sounds, get free ones, set the volume, or pause it. Windows needs no extra permission.

To stop the double chime, turn off **Play a sound when a notification arrives** under **Windows Settings → System → Notifications → <app>**, plus the app's own sound setting if it has one (in Discord: **User Settings → Notifications → Sounds → Message**). Keep notification banners on.

To uninstall: `powershell -ExecutionPolicy Bypass -File windows\uninstall.ps1`.

## Sounds

- **Built-in:** Pling, Droplet, Bubble, Marimba, Coin, Soft bell, Knock knock, Spark, Chirp, Ding dong, Woodblock, Rise, Fall, Glint, Tap tap, Laser, Doorbell, Arcade, Twinkle, Low hum, Zip, Click, Duet, Triad.
- **More free sounds** (downloaded on demand): Kalimba, Glass rim, Pop, Bright chord, Blip, Harp run.

All of them are original and generated by [`tools/make-sounds.py`](tools/make-sounds.py), so they're free to use and share. Copyrighted songs aren't included because they can't be redistributed. Add any song you own through **Your sounds**.

## Troubleshooting

The log shows what Pling is doing:

- Mac: `tail ~/Library/Logs/Pling.log`
- Windows: `%LOCALAPPDATA%\Pling\Pling.log`

You should see `watching notification banners`, then a line naming the app each time a sound plays. `waiting for Accessibility access` means the permission isn't on for pling-watcher.

Pling only reacts when the app actually shows a notification popup. If the app doesn't notify you (a muted channel, Focus mode, or you're looking at that chat), Pling stays quiet too.

## Contributing

Contributions are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md). Every pull request needs the maintainer's approval before it's merged.

Pling is not affiliated with Discord or any other app it works with.
