# Alaa OS

A home screen and tools for a jailbroken Kindle (Paperwhite 4), running inside KOReader. It adds a book called **Alaa OS** to
your Kindle home screen. Tap it and you get:

- **Sync now** (or **Connect to my website** the first time): connect once and it stays connected. The home screen always says whether you are connected and when it last synced, and Alaa OS syncs by itself each time it opens (if Wi-Fi is already on). It pulls new wallpapers, books and word lists and applies the settings you chose on your control website
  (repository **kindleos**, the website for this project). No cable and no SSH after the first install. **Check connection** in the connection menu tells you in a few seconds whether the website answers and your password is right.
- **Notes**: write notes on the Kindle or on the website's Notes tab; they sync both ways (the newest edit wins; a deleted note stays deleted). Notes are plain text, so keep secrets out of them.
- **Status**: there is no button; swipe down from the top (or up from the bottom) for the time, date, battery, Wi-Fi, free space and brightness.
- **Games**: **Chess** and **Checkers** against the computer (Easy, Medium, Hard) or with a friend (pass the Kindle); **Hangman** in Arabic or English; **برا السالفة** and **Mafia**, both in Arabic or English, for groups passing the Kindle around. You can type the players' names once ("Give the Kindle to Rayan" / "اعطي الجوال لريان"); the Kindle remembers them. In برا السالفة one player is outside and does not know the word; everyone votes secretly, and then the outsider, caught or not, must pick the word from 8 choices. In Mafia (5 to 12 players) the Kindle deals the secret roles and plays the narrator: mafia, doctor, detective and citizens. The word lists come from the website's **Words** tab, so adding words needs no new version: they arrive at the next sync.
- **Wallpapers**: your own pictures as the sleep screen.
- **Continue reading**: a wide row on the home screen with the book you were last reading and how far you got. One tap opens it, and leaving the book comes back here. With no book started yet the row opens My library.
- **My library**: your own library as a grid of covers (not KOReader's file browser). Tabs for **Books**, **Manga** and **Apps**; a search button (top left); sorting (A-Z, newest, last read); reading progress under each book; files named like "One Piece ch 1, ch 2..." are grouped into one series. Covers come from KOReader's cover extractor when it is available, otherwise you see the title's letters. Tap a book to open it; leave the book and you are back here. **All files** opens KOReader's file browser.
- **Status panel**: swipe down from the top (or up from the bottom) on Alaa OS screens for the time, date, battery, Wi-Fi, free space, the brightness (-, +, On/Off), and switches for **Wi-Fi** and **dark mode**.
- **Update**: updates Alaa OS itself, but **only when you press it**. Alaa OS never checks for or installs updates on its own.

No internet is needed for chess or wallpapers, and no engine file for chess.

## Download and install

1. **Download.** On this repository's **Releases** page (right side of the repository page) download `alaaos-<version>.zip`
   and unzip it. (The repository is private, so you must be logged in to GitHub.)
2. **Make sure you have:** the Kindle and your computer on the same Wi-Fi, and **SSH over Wi-Fi** switched on in Jobman on the
   Kindle (Jobman is installed by KPM; you did this when you jailbroke it).
3. **Install (once).** In a terminal inside the unzipped folder:
   ```bash
   ./install_to_kindle.sh root@YOUR_KINDLE_IP
   ```
   It shows exactly what it will add, asks `y/N`, then `ssh` asks for the Kindle's password (you type it; the script never sees
   it). It only **adds** two things and never deletes or changes your books or KOReader:
   - `koreader/plugins/alaaos.koplugin` (the plugin)
   - `documents/AlaaOS.sh` (the "Alaa OS" book)
4. **Open it.** On the Kindle home screen tap the book **Alaa OS** (it can take a minute to appear).
5. **Connect to your website** (once): **Sync with my website > Set up**, type the website address and the Kindle password.
   After this, everything is done from the website.

The installer also makes your **secret update key** on your computer (`~/.config/alaaos/update.key`) and copies it to the Kindle
(`koreader/settings/alaaos_update.key`). Keep a backup of that file. An existing key on the Kindle is never replaced.

Turn Wi-Fi SSH off in Jobman afterwards; after this one install you do not need SSH any more.

**Remove:** delete `koreader/plugins/alaaos.koplugin` and `documents/AlaaOS.sh` on the Kindle (and
`koreader/settings/alaaos_*.lua` for saved data).

## Updates (only when you press Update)

Nothing updates by itself. In Alaa OS, tap **Alaa OS 0.6.6 - Update** at the bottom of the home screen, then **Check for an update**.
The Kindle looks at the newest **GitHub release of this repository** (no website, no setup, no password). If a newer version is
there, you are asked "Update now?"; only if you say yes does anything change.

It only installs if **all** of this holds:

1. It is **signed with your secret key**, the one the installer put on the Kindle. The key never leaves your computer and your
   Kindle, so even if this repository or your GitHub account were hacked, nobody could send your Kindle code it would accept.
   (This is why the repository can safely be public.)
2. It is **newer** than the installed version (no downgrades).
3. The download matches the signed **size and SHA-256**, and comes from this repository's GitHub releases only.
4. Every path inside the zip stays inside the plugin folder (no `..`, no absolute paths, no links, limited size and file count).
5. All the new Lua files **load** and the new version really is the version it claims.

Then it is unpacked next to the old one and swapped in; the old version is kept as `alaaos.koplugin.old`. **Update > Go back to
version X** switches back (and forward again). Your saved games, wallpapers and settings are never touched. KOReader then asks to
restart. If anything fails at any step, nothing on the Kindle has changed. Your website password is never sent to GitHub.

**Publish an update: one command**, on your computer in this folder:

```bash
# raise the number in VERSION and in alaaos.koplugin/alaaos/version.lua (make_release.sh checks they match), commit, push, then:
./publish_update.sh "What is new in this version"
```

It runs the tests, builds the zip, signs it with your key, and creates the GitHub release. Then on the Kindle: **Update > Check for an
update**. (The key stays on your computer on purpose: if GitHub could sign updates, GitHub being hacked would be enough to attack your
Kindle.) If you lose the key you can still reinstall once with `install_to_kindle.sh` (SSH), which makes a new one.

**Backup route:** if GitHub has nothing and your website is set up, the Kindle also looks at the website's *Updates* tab
(upload the signed `.zip` and `.json` there). You normally never need this. Changes to the launcher book (`AlaaOS.sh`) or the
installer are not part of an update; only the plugin is.

## How it starts

The book **Alaa OS** is a "scriptlet" (a `.sh` file in `documents`, shown by the Kindle as a book, documented on
kindlemodding.org). Tapping it leaves a one-time note (`koreader/alaaos_open_home`) and starts KOReader the documented way
(`/var/local/kmc/bin/kpm launch koreader`). The plugin sees the note, deletes it, and opens Alaa OS. You can also open it from
inside KOReader: **Tools menu > Alaa OS**.

## What is in this repository

```
alaaos.koplugin/        the plugin (copied to koreader/plugins/ on the Kindle)
  main.lua              Tools menu entry; opens Alaa OS when the launcher book asks (or when your settings say so)
  alaaos/home.lua       the home screen
  alaaos/library.lua    My library (shelves of what you added)
  alaaos/games.lua      list of games  <- add new games here
  alaaos/chess/         rules.lua, game.lua, ai.lua (plain Lua), boardwidget.lua, screen.lua
  alaaos/checkers/      rules.lua, ai.lua (plain Lua), screen.lua
  alaaos/hangman/, barra/, mafia/   logic.lua (plain Lua, tested without KOReader), screen.lua; built-in words in hangman/words.lua and barra/logic.lua (the website's copies win once synced, see alaaos/wordpacks.lua)
  alaaos/continue.lua   the "Continue reading" row (last book + progress)
  alaaos/partyui.lua    the one page style (title, text, buttons) the party games use
  alaaos/wallpapers.lua, wallpapers_ui.lua    sleep-screen wallpapers
  alaaos/sync.lua, sync_ui.lua, syncutil.lua, net.lua, settings_apply.lua, settings_schema.json    sync with the website
  alaaos/update.lua, update_ui.lua, updatecore.lua, version.lua    the Update button (signed, checked, with a way back)
launcher/AlaaOS.sh      the "Alaa OS" book
install_to_kindle.sh    copies the plugin and the book to the Kindle over Wi-Fi SSH (asks first, only adds)
make_release.sh         builds dist/alaaos-<version>.zip (what the Releases page offers)
publish_update.sh       build + sign + create the GitHub release, in one command
tools/                  PC tools: make_wallpaper.py, send_wallpaper.sh, sign_update.py, get_test_koreader.sh
tests/                  unit tests + headless KOReader tests
```

## Chess

Tap a piece, tap where it goes (dots = legal moves). Buttons: **Undo**, **Hint**, **Flip**, **New game** (play the computer: choose
level and side, or **Two players**). In two-player games a box says "Black's turn. Hand the Kindle to Black." with a **Black is ready**
button; pressing it turns the board to face the next player. The game is saved after every move.

## Sync with the website, and what it will and will not do

- Books and manga go to `Alaa Library/Books` and `Alaa Library/Manga` inside KOReader's home folder (`/mnt/us` on a Kindle);
  wallpapers go to `koreader/alaaos/wallpapers/`.
- It **never deletes or overwrites** anything: a file with the same name is left alone. Downloads are written to `.part` first.
- It applies only the settings in `alaaos.koplugin/alaaos/settings_schema.json` (9 of them), and only when you changed them on the
  website since the last sync. Everything that arrives from the website is checked first (file names, shelves, sizes, values).
- Apps are never installed automatically.

## Wallpapers

Easiest: the website's **Wallpapers** tab (make from a photo or text, choose what the Kindle shows, then Sync). On the Kindle,
**Alaa OS > Wallpapers** lets you choose *Random*, *In order* or *One picture* (with a preview) and put KOReader's normal sleep screen
back. It only sets **KOReader's** sleep screen, so the picture shows when you press the power button while KOReader is open; the
Kindle's own lock screen on firmware 5.18 is not changed. Alaa OS also switches off KOReader's "Sleeping" message box while wallpapers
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
plugin left byte for byte unchanged. The sync and update tests need the website repository next to this one (`../kindleos`) or `ALAAOS_SITE_DIR=/path/to/it`; it also runs a
deliberately malicious website to prove the Kindle refuses path tricks, forbidden shelves, fake sizes and unknown settings.
`run_tests.sh` also checks that the list of settings here is identical to the website's copy.

Build a release: `./make_release.sh` (creates `dist/alaaos-<version>.zip`).

## Not tested

Everything was tested on a computer with KOReader desktop and a local copy of the website. Not tested on a real Kindle: HTTPS to
Vercel, the scriptlet launch, how fast the computer plays chess on the Kindle's slower processor (its moves are time-limited, so it
plays a little weaker there), e-ink refresh behaviour, and the real power-button sleep screen.
