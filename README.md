# KindleOS

![KindleOS: home screen, chess, terminal and spin the wheel](docs/screenshots/overview.png)

*Pictures are KindleOS running in KOReader on a computer at the Paperwhite 4's screen size, not photos of a Kindle.*

A home screen and tools for a jailbroken Kindle (Paperwhite 4), running inside KOReader. It adds a book called **KindleOS** to
your Kindle home screen. Tap it and you get:

- **Sync with a website** (optional): the Kindle can sync wallpapers, books, notes and word lists with a small control website that you
  host yourself. The website is a separate project, **[kindleos-website](https://github.com/alaaabukhamseen/kindleos-website)**, with its own setup steps. Skip this tile if you do not have one;
  everything else below works without it. Once connected, the home screen says whether you are connected and when it last synced, and KindleOS syncs each time it opens (if Wi-Fi is already on). **Check connection** tells you in a few seconds whether the website answers and your password is right.
- **Notes**: write notes on the Kindle or on the website's Notes tab; they sync both ways (the newest edit wins; a deleted note stays deleted). Notes are plain text, so keep secrets out of them.
- **Status**: there is no button; swipe down from the top (or up from the bottom) for the time, date, battery, Wi-Fi, free space and brightness.
- **Games**: **Chess** and **Checkers** against the computer (Easy, Medium, Hard) or with a friend (pass the Kindle); **Hangman** in Arabic or English; **برا السالفة** and **Mafia**, both in Arabic or English, for groups passing the Kindle around. You can type the players' names once ("Give the Kindle to Rayan" / "اعطي الجوال لريان"); the Kindle remembers them. In برا السالفة one player is outside and does not know the word; everyone votes secretly, and then the outsider, caught or not, must pick the word from 8 choices. In Mafia (5 to 12 players) the Kindle deals the secret roles and plays the narrator: mafia, doctor, detective and citizens. The word lists come from the website's **Words** tab, so adding words needs no new version: they arrive at the next sync.
- **Wallpapers**: your own pictures as the sleep screen.
- **Terminal**: a real shell on the Kindle (own VT100/xterm emulator), with a key row (Esc, Tab, Ctrl, Alt, arrows), several tabs that keep running when you leave the screen, and copy. **Copy and send to website** saves the copied text as a note (needs the optional website).
- **Weather**: the weather now and the next four days (high, low, chance of rain), for the city you pick on the optional website. The Kindle never contacts a weather service itself; the website fetches it and the Kindle keeps the last value it received at a sync. The **Update** button in the screen runs a sync. The swipe-down status panel shows the same weather in one line.
- **TV remote**: buttons for an Android TV / Google TV (Sony, TCL, Xiaomi, Chromecast with Google TV, ...) on the same home Wi-Fi: power, volume, mute, arrows, OK, back, home, menu, play/pause, channels, a live **Keyboard** that types into the TV's search fields as you tap each key (letters, numbers, space and a few marks; no Arabic, the TV has no keys for it), and **hold to repeat** on arrows, volume and channel buttons. First time: tap **TV remote > Set up TV**, type the TV's address (like `192.168.1.50`), then the 6-character code the TV shows. The installer makes a certificate on your computer (needs `openssl`) that introduces the Kindle to the TV; only private home addresses are accepted. **Honest note:** this was only tested against a pretend TV written for the tests, not every real TV, so it may need fixes: please open an issue with your TV model if it does not work. Built from the public description of the Android TV Remote v2 protocol ([androidtvremote2](https://github.com/tronikos/androidtvremote2), [write-up by Aymkdn](https://github.com/Aymkdn/assistant-freebox-cloud/wiki/Google-TV-(aka-Android-TV)-Remote-Control-(v2))). It works only while the Kindle and the TV are on the same network.
- **Smart home** (Tools): big tiles for the lights, switches, fans, locks, covers and scenes you pick from [Home Assistant](https://www.home-assistant.io/) (idea from [open-homeview](https://github.com/miladd3/open-homeview)); tap a tile to switch it, sensors show their value. Set up once: your Home Assistant address (like `192.168.1.5`) and a long-lived access token. Make the token for a normal (non-admin) Home Assistant user, because the Kindle stores it in a plain file (permissions 600). Only home-network addresses over plain http are accepted. Tested against a pretend Home Assistant, not every setup.
- **Reading stats** (Tools): today, last 7 and 30 days, reading streak, books finished, a 7-day chart and your most-read books, read from KOReader's own reading history (turn on KOReader's *Reading statistics* plugin to record it).
- **Dashboard** (Tools): the time, date, battery, weather, the book you are reading and today's reading minutes on one screen (updates once a minute).
- **Library tab on the website**: the Kindle reports its books (title, author, format, size, % read) at each sync and the site shows them with search.
- **Battery saver** (Tools): one tap sets KOReader's own power options: sleep after 1-2 idle minutes (stock is 15), Wi-Fi turns itself off when idle, the Kindle powers off after a long idle time, gentler scrolling. **Normal** puts your old values back exactly. The sleep timers start after a KOReader restart (the screen offers one).
- **Pair with a website (no password)**: on a shared KindleOS website the Kindle shows a short code (KindleOS > Connection > Pair with a website) and you type it on the website once. The Kindle then gets its own secret key. Books and wallpapers you add wait on the website only until the Kindle has downloaded them, then the website deletes its copy. Several Kindles can share one website space (up to 5); a file is deleted from the website once every linked Kindle has it, and the website lets you name each Kindle and shows its battery and last sync.
- **Automatic sync**: while the Kindle is awake and Wi-Fi is already on, KindleOS syncs by itself when the last sync is older than 1, 3 (default), 6 or 12 hours, and shortly after the Kindle wakes up. Change or switch it off in Connection. It never turns Wi-Fi on by itself, and a sleeping Kindle cannot sync (KOReader does not run while it sleeps).
- **Tools**: calculator, unit converter, days between two dates, spin the wheel, and **Screen refresh** settings (how often each KindleOS screen does a full e-ink refresh, to reduce ghosting).
- **Continue reading**: a wide row on the home screen with the book you were last reading and how far you got. One tap opens it, and leaving the book comes back here. With no book started yet the row opens My library.
- **My library**: your own library as a grid of covers (not KOReader's file browser). Tabs for **Books**, **Manga** and **Apps**; a search button (top left); sorting (A-Z, newest, last read); reading progress under each book; files named like "One Piece ch 1, ch 2..." are grouped into one series. Covers come from KOReader's cover extractor when it is available, otherwise you see the title's letters. Tap a book to open it; leave the book and you are back here. **All files** opens KOReader's file browser.
- **Status panel**: swipe down from the top (or up from the bottom) on KindleOS screens for the time, date, battery, Wi-Fi, free space, the brightness (-, +, On/Off), and switches for **Wi-Fi** and **dark mode**.
- **Update**: updates KindleOS itself, but **only when you press it**. KindleOS never checks for or installs updates on its own.

No internet is needed for chess or wallpapers, and no engine file for chess.

## Screenshots

| | | |
|---|---|---|
| ![Home](docs/screenshots/home.png)<br>Home | ![Chess](docs/screenshots/chess.png)<br>Chess | ![Checkers](docs/screenshots/checkers.png)<br>Checkers |
| ![Terminal](docs/screenshots/terminal.png)<br>Terminal | ![Calculator](docs/screenshots/calculator.png)<br>Calculator | ![Unit converter](docs/screenshots/unit-converter.png)<br>Unit converter |
| ![Spin the wheel](docs/screenshots/spin-the-wheel.png)<br>Spin the wheel | ![Mafia](docs/screenshots/mafia.png)<br>Mafia (the Kindle is the narrator) | ![Hangman in Arabic](docs/screenshots/hangman-arabic.png)<br>Hangman in Arabic |

## What you need

- A **jailbroken Kindle with KOReader and KPM installed**. KindleOS was built and tested on a **Paperwhite 4 (firmware 5.18.1.1.1)**;
  other models are untested. To jailbreak and install KOReader, follow the guides at **kindlemodding.org**. KindleOS does not do that for you.
- **SSH over Wi-Fi** switched on in **Jobman** on the Kindle (KPM installs Jobman).
- A computer on the **same Wi-Fi** with a terminal, `ssh`, `tar`, `python3` and `unzip`. Linux and macOS have these. Windows is untested
  (try WSL).
- The Kindle's **IP address** (your router's list of connected devices shows it) and its SSH password.

## Install

1. **Download** `kindleos-<version>.zip` from the [latest release](https://github.com/alaaabukhamseen/kindleos/releases/latest)
   (under **Assets**) and unzip it.
2. **Open a terminal inside the unzipped folder** and run (replace `KINDLE_IP` with the Kindle's address, for example `192.168.1.50`):
   ```bash
   ./install_to_kindle.sh root@KINDLE_IP
   ```
   If your computer says "permission denied", run `sh install_to_kindle.sh root@KINDLE_IP` instead.
3. It shows exactly what it will add and asks `Continue? [y/N]`. Type `y`. Then `ssh` asks for the Kindle's SSH password: you
   type it, and the script never sees it. It only **adds** these, and never deletes or changes your books, KOReader or Kindle system files:
   - `koreader/plugins/kindleos.koplugin` (the plugin)
   - `documents/KindleOS.sh` (the "KindleOS" book)
   - `koreader/settings/kindleos_update.key` (your own update key, see below)
4. **Open it.** On the Kindle home screen tap the book **KindleOS** (it can take a minute to appear). It starts KOReader and opens
   the KindleOS home screen. You can also open it from inside KOReader: **Tools menu > KindleOS**.
5. Turn **Wi-Fi SSH off** in Jobman afterwards. You do not need SSH again unless you install an update (see below).

**Coming from Alaa OS (the old name)?** The installer finds the old install in step 5 and offers to copy its saved settings, notes and update
key to the new names, rename its wallpaper and library folders, and remove the old plugin and book. Say `y` and nothing else is needed. A few
small preferences (for example the library sort order and party-game names) start fresh.

**If it fails:** `KOREADER folder not found` or `KPM not found` means KOReader or KPM is not installed where the Kindle's standard
setup puts it. `Connection refused` or a timeout means Wi-Fi SSH is off in Jobman or the IP address is wrong. Nothing is changed when
the installer stops.

**The update key.** The installer makes a random secret key on your computer (`~/.config/kindleos/update.key`) and copies it to the Kindle.
Keep a backup of that file. An existing key on the Kindle is never replaced. The key is yours alone; it is never uploaded anywhere.

**Remove:** delete `koreader/plugins/kindleos.koplugin` and `documents/KindleOS.sh` on the Kindle (and
`koreader/settings/kindleos_*.lua` for saved data).

## Updates

**To update (everyone):** download the newest `kindleos-<version>.zip` from the
[Releases page](https://github.com/alaaabukhamseen/kindleos/releases/latest), unzip it, turn on Wi-Fi SSH in Jobman and run
`./install_to_kindle.sh root@KINDLE_IP` again. It copies the new plugin over the old one. Your settings, saved games, notes and
wallpapers are kept.

**The Update button inside KindleOS** (tap **KindleOS X.Y.Z - Update** at the bottom of the home screen, then **Check for an update**)
only installs releases that are signed with the key stored on that Kindle. Releases published here are signed with the author's
key, and your Kindle has your own key, so the button will refuse them ("not signed with your key"). That is on purpose and safe; use
the installer above. The button is for someone who builds and signs their own releases (see **Publish an update** below).

Nothing ever updates by itself. KindleOS never checks for or installs updates unless you press the button.

The button only installs if **all** of this holds:

1. It is **signed with your secret key**, the one the installer put on the Kindle. The key never leaves your computer and your
   Kindle, so even if this repository or your GitHub account were hacked, nobody could send your Kindle code it would accept.
   (This is why the repository can safely be public.)
2. It is **newer** than the installed version (no downgrades).
3. The download matches the signed **size and SHA-256**, and comes from this repository's GitHub releases only.
4. Every path inside the zip stays inside the plugin folder (no `..`, no absolute paths, no links, limited size and file count).
5. All the new Lua files **load** and the new version really is the version it claims.

Then it is unpacked next to the old one and swapped in; the old version is kept as `kindleos.koplugin.old`. **Update > Go back to
version X** switches back (and forward again). Your saved games, wallpapers and settings are never touched. KOReader then asks to
restart. If anything fails at any step, nothing on the Kindle has changed. Your website password is never sent to GitHub.

**Publish an update: one command**, on your computer in this folder:

```bash
# raise the number in VERSION and in kindleos.koplugin/kindleos/version.lua (make_release.sh checks they match), commit, push, then:
./publish_update.sh "What is new in this version"
```

It runs the tests, builds the zip, signs it with your key, and creates the GitHub release. Then on the Kindle: **Update > Check for an
update**. (The key stays on your computer on purpose: if GitHub could sign updates, GitHub being hacked would be enough to attack your
Kindle.) If you lose the key you can still reinstall once with `install_to_kindle.sh` (SSH), which makes a new one.

**Backup route:** if GitHub has nothing and your website is set up, the Kindle also looks at the website's *Updates* tab
(upload the signed `.zip` and `.json` there). You normally never need this. Changes to the launcher book (`KindleOS.sh`) or the
installer are not part of an update; only the plugin is.

## How it starts

The book **KindleOS** is a "scriptlet" (a `.sh` file in `documents`, shown by the Kindle as a book, documented on
kindlemodding.org). Tapping it leaves a one-time note (`koreader/kindleos_open_home`) and starts KOReader the documented way
(`/var/local/kmc/bin/kpm launch koreader`). The plugin sees the note, deletes it, and opens KindleOS. You can also open it from
inside KOReader: **Tools menu > KindleOS**.

## What is in this repository

```
kindleos.koplugin/        the plugin (copied to koreader/plugins/ on the Kindle)
  main.lua              Tools menu entry; opens KindleOS when the launcher book asks (or when your settings say so)
  kindleos/home.lua       the home screen
  kindleos/library.lua    My library (shelves of what you added)
  kindleos/games.lua      list of games  <- add new games here
  kindleos/chess/         rules.lua, game.lua, ai.lua (plain Lua), boardwidget.lua, screen.lua
  kindleos/checkers/      rules.lua, ai.lua (plain Lua), screen.lua
  kindleos/hangman/, barra/, mafia/   logic.lua (plain Lua, tested without KOReader), screen.lua; built-in words in hangman/words.lua and barra/logic.lua (the website's copies win once synced, see kindleos/wordpacks.lua)
  kindleos/continue.lua   the "Continue reading" row (last book + progress)
  kindleos/partyui.lua    the one page style (title, text, buttons) the party games use
  kindleos/wallpapers.lua, wallpapers_ui.lua    sleep-screen wallpapers
  kindleos/sync.lua, sync_ui.lua, syncutil.lua, net.lua, settings_apply.lua, settings_schema.json    sync with the website
  kindleos/update.lua, update_ui.lua, updatecore.lua, version.lua    the Update button (signed, checked, with a way back)
launcher/KindleOS.sh      the "KindleOS" book
install_to_kindle.sh    copies the plugin and the book to the Kindle over Wi-Fi SSH (asks first, only adds)
make_release.sh         builds dist/kindleos-<version>.zip (what the Releases page offers)
publish_update.sh       build + sign + create the GitHub release, in one command
tools/                  PC tools: make_wallpaper.py, send_wallpaper.sh, sign_update.py, get_test_koreader.sh
tests/                  unit tests + headless KOReader tests
```

## Chess

Tap a piece, tap where it goes (dots = legal moves). Buttons: **Undo**, **Hint**, **Flip**, **New game** (play the computer: choose
level and side, or **Two players**). In two-player games a box says "Black's turn. Hand the Kindle to Black." with a **Black is ready**
button; pressing it turns the board to face the next player. The game is saved after every move.

## Sync with the website, and what it will and will not do

- Books and manga go to `KindleOS Library/Books` and `KindleOS Library/Manga` inside KOReader's home folder (`/mnt/us` on a Kindle);
  wallpapers go to `koreader/kindleos/wallpapers/`.
- It **never deletes or overwrites** anything: a file with the same name is left alone. Downloads are written to `.part` first.
- It applies only the settings in `kindleos.koplugin/kindleos/settings_schema.json` (9 of them), and only when you changed them on the
  website since the last sync. Everything that arrives from the website is checked first (file names, shelves, sizes, values).
- Apps are never installed automatically.

## Wallpapers

Easiest: the website's **Wallpapers** tab (make from a photo or text, choose what the Kindle shows, then Sync). On the Kindle,
**KindleOS > Wallpapers** lets you choose *Random*, *In order* or *One picture* (with a preview) and put KOReader's normal sleep screen
back. It only sets **KOReader's** sleep screen, so the picture shows when you press the power button while KOReader is open; the
Kindle's own lock screen on firmware 5.18 is not changed. KindleOS also switches off KOReader's "Sleeping" message box while wallpapers
are used, because it would cover the picture.

Without the website: `python3 tools/make_wallpaper.py photo me.jpg` (or `text "..."`) and `./tools/send_wallpaper.sh root@KINDLE_IP wallpapers/*.png`.

## Tests

KOReader desktop is only used to run the tests on a computer (it never goes on the Kindle):

```bash
tools/get_test_koreader.sh   # downloads KOReader desktop v2026.07.1 into dev/, checks its SHA-256
./run_tests.sh               # rules, game, computer, sync and update safety checks (308 checks) + wallpaper tool, signing and publishing tests (30)
tests/ui/run_all.sh          # chess, two-player chess, wallpapers, a full sync, and the update flow in a headless KOReader
```

The update test publishes one good update, a release built by the real scripts, and a dozen bad ones (wrong key, altered download,
path tricks, links, broken code, lying version, missing files, downgrades) and checks that every bad one is refused with the installed
plugin left byte for byte unchanged. The sync, notes, home and update UI tests need the website repository (not public, so they are skipped when it is missing; put it next to this one as `../kindleos-website` or set `KINDLEOS_SITE_DIR=/path/to/it`); they also run a
deliberately malicious website to prove the Kindle refuses path tricks, forbidden shelves, fake sizes and unknown settings.
`run_tests.sh` also checks that the list of settings here is identical to the website's copy.

Build a release: `./make_release.sh` (creates `dist/kindleos-<version>.zip`).

## Not tested

Everything was tested on a computer with KOReader desktop and a local copy of the website. Not tested on a real Kindle: HTTPS to
Vercel, the scriptlet launch, how fast the computer plays chess on the Kindle's slower processor (its moves are time-limited, so it
plays a little weaker there), e-ink refresh behaviour, and the real power-button sleep screen.

## Suggest or add something

You are welcome to suggest ideas, report bugs and send code. I decide what goes in: every suggestion and pull request gets a yes or a
no. Read [CONTRIBUTING.md](CONTRIBUTING.md) for the rules, then open an [issue](https://github.com/alaaabukhamseen/kindleos/issues/new/choose).
Ideas so far are in [IDEAS.md](IDEAS.md).

## License

MIT, see [LICENSE](LICENSE).
