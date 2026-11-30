# Contributing to Pling

Thanks for helping. Pling is small on purpose, so the bar for changes is: does it stay easy to read and does it keep the promises in the README (no network from the watcher, no reading other files, no saving notification text).

## How to contribute

1. Fork the repo and create a branch.
2. Make your change. Keep it focused: one fix or feature per pull request.
3. Test it on your own machine:
   - Mac: `./install.sh`, re-allow pling-watcher in Accessibility, then send yourself a Discord message and check `~/Library/Logs/Pling.log`.
   - Windows: `powershell -ExecutionPolicy Bypass -File windows\install.ps1`, then check `%LOCALAPPDATA%\Pling\Pling.log`.
4. Open a pull request that says what you changed, why, and how you tested it (Mac or Windows version).

Every pull request is reviewed and must be approved by the maintainer before it can be merged.

## Good first contributions

- Testing the Windows version and reporting what happens.
- Support for other apps besides Discord (Slack, Teams…), as an opt-in setting.
- New original sounds: add them to `tools/make-sounds.py`.

## Sounds

Only add sounds you made yourself or that are explicitly free to redistribute (CC0 or similar). No copyrighted music.
