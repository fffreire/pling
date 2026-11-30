# Pling

Give Discord messages on your Mac a sound of your choice.

Pling is a single file of about 90 lines of Swift ([`main.swift`](main.swift)). You can read all of it in two minutes.

## What Pling does and doesn't touch

To notice that Discord just showed a notification, Pling needs macOS **Full Disk Access**. macOS keeps the notification list in a protected location, and Full Disk Access is the only way any app can read it. That sounds like a lot, so here is exactly what Pling does with it:

- **Reads one number and nothing else.** Once a second, Pling asks the macOS notification list for the ID of the newest Discord notification: `select max(rec_id) ... where identifier = 'com.hnc.discord'`. When that number goes up, it plays your sound.
- **Never reads your messages.** It doesn't look at notification text, titles, senders or any other app's notifications.
- **Never opens any other file** on your computer, apart from the sound file you choose.
- **No internet.** Pling makes no network connections: no analytics, no update checks, no servers.
- **Writes only one file:** a log line each time it plays a sound, in `~/Library/Logs/Pling.log`.
- **Changes nothing.** It opens the notification list read-only.

You don't have to take my word for it. Search `main.swift` for anything that opens a file or a network connection.

## Don't trust me? Build it yourself

That's the point. There's no download and no prebuilt app. The install script compiles `main.swift` on your own Mac with Apple's Swift compiler, so the app you run is built from code you can see. You're welcome to fork or copy this repo and change anything you like (MIT license).

## Install

You need the Xcode Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/fffreire/pling.git
cd pling
./install.sh
```

This builds `/Applications/Pling.app` and starts it at login with the Glass sound. Pling has no window and no Dock icon.

Then:

1. **Allow it to read notifications:** open **System Settings → Privacy & Security → Full Disk Access**, click **+**, choose **Applications → Pling**, and switch it on.
2. **Restart Pling:** `./install.sh`
3. **Turn off Discord's own sound:** in Discord, open **User Settings → Notifications → Sounds** and switch off **Message**. Keep desktop notifications on, since Pling reacts to them.
4. **Still hear two chimes?** Open **System Settings → Notifications → Discord** and switch off **Play sound for notification**. Leave banners on.

## Test it

```sh
/Applications/Pling.app/Contents/MacOS/Pling --test
```

This plays the sound once and confirms Pling can see Discord's notifications. Then have someone send you a message while Discord is in the background, and check the log:

```sh
tail ~/Library/Logs/Pling.log
```

## Use your own sound

Any MP3, WAV, AIFF or M4A file works:

```sh
./install.sh ~/Music/my-sound.mp3
```

Run it again any time to switch sounds. macOS built-in sounds are in `/System/Library/Sounds/`.

## Uninstall

```sh
./uninstall.sh
```

Then remove Pling from the Full Disk Access list.

## Limits

- Pling only plays a sound when Discord shows a macOS notification. If Discord doesn't notify you (a muted channel, or you're looking at that chat), Pling stays quiet too.
- Pling is not affiliated with Discord.
