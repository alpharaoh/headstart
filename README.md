<div align="center">

<img src=".github/images/banner.jpg" alt="Headstart. Your Granola notes, already running when the meeting starts." width="100%">

<br><br>

<a href="https://github.com/alpharaoh/headstart/releases/latest/download/Headstart.dmg"><img src=".github/images/download.svg" alt="Download for Mac" height="52"></a>

<sub>Free and open source. macOS 14.4 or later, Apple and Intel. <a href="https://headstart-website.vercel.app">See the website</a>.</sub>

</div>

<br>

Headstart is a small Mac menu bar app. It opens [Granola](https://www.granola.ai) and starts your notes just before every meeting, checks that they are really recording, and tells you when they are not.

<table>
<tr>
<td width="50%"><img src=".github/images/panel.jpg" alt="The menu bar panel with the next meetings"></td>
<td width="50%"><img src=".github/images/settings.jpg" alt="The settings window"></td>
</tr>
</table>

## What it does

- **Starts early.** Your notes open two minutes before each meeting, or whenever you choose.
- **Uses the right note.** If the meeting already has a note, Headstart carries on in it.
- **Speaks up.** If recording never starts, or stops during a call, you get an alert.
- **Knows what to skip.** All-day events, declined invites, and events with no guests or call link are left alone.
- **Waits its turn.** If a call runs over, it does not switch notes in the middle.
- **Asks first** before taking notes for a call that is not on your calendar.

## Install

1. [Download Headstart](https://github.com/alpharaoh/headstart/releases/latest/download/Headstart.dmg), open the file, and drag the app into Applications.
2. Open Headstart. Your Mac will say it could not check the app. Click **Done**.
3. Go to **System Settings**, then **Privacy & Security**. Scroll down and click **Open Anyway**.

Setup then helps you connect Google Calendar, which takes about a minute.

> Steps 2 and 3 are there because this is a free project without a paid Apple developer account. If you prefer, [build it yourself](#build-it-yourself).

## Good to know

- **Recording is automatic.** Tell the people you meet with, and get their agreement where the law asks for it.
- **Your data stays with you.** Headstart has no account and no tracking, and sends nothing anywhere. Its log, which includes meeting titles, stays in `~/Library/Logs/Headstart.log`.
- **Shared calendars.** Turn off calendars that belong to other people, or their meetings will start notes too.
- **New events take a few minutes** to reach your Mac, because macOS decides when to sync.
- **After an update,** macOS may ask for calendar access again.
- **A Granola update could break it.** Headstart relies on a Granola link that is not documented. If that happens, you will see the alert at each meeting.

<details>
<summary><b>Uninstall</b></summary>
<br>

Turn off **Open at login** in Settings, quit Headstart from its panel, and move it from Applications to the Trash. To remove your settings and log too:

```bash
rm -rf ~/.config/headstart ~/Library/Logs/Headstart.log
```

</details>

## Build it yourself

You need Apple's command line tools (`xcode-select --install`).

```bash
git clone https://github.com/alpharaoh/headstart.git
cd headstart
./build.sh
```

| Command | What it does |
| --- | --- |
| `./build.sh` | Tests, builds, installs into `~/Applications` and opens the app |
| `./build.sh test` | Runs the tests |
| `./build.sh dmg` | Makes `build/Headstart.dmg` (needs [uv](https://docs.astral.sh/uv/)) |
| `./build.sh remove` | Removes the app and keeps your settings |

`Sources/Rules.swift` makes every decision and has no side effects, so start there. `Sources/main.swift` checks the calendar and microphone every five seconds and acts on those rules.

With a paid Apple developer account, `./build.sh dmg` also signs and notarizes the app, which removes the warning on first open. It needs a Developer ID Application certificate in your keychain, and your account saved once with `xcrun notarytool store-credentials headstart`.

The website is plain HTML in [`website`](website). To host it on Vercel, import this repo and set **Root Directory** to `website`. There is nothing to build.

<br>

<div align="center">
<sub>Not made by or connected to Granola. <a href="LICENSE">MIT licence</a>.</sub>
</div>
