# Alaa OS

A home screen and tools for a jailbroken Kindle (Paperwhite 4), running inside KOReader. It adds a book called **Alaa OS** to
your Kindle home screen. Tap it and you get:

- **Sync with my website**: pulls new wallpapers and books and applies the settings you chose on your control website
  (repository **kindleos**, the website for this project). No cable and no SSH after the first install.
- **Games**: Chess against the computer (Easy, Medium, Hard) or with a friend: two players, pass the Kindle.
- **Wallpapers**: your own pictures as the sleep screen.
- **My library**: back to KOReader's file browser.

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

Turn Wi-Fi SSH off in Jobman afterwards; you only need it to install or update.

**Update:** download the newer zip and run the installer again (it replaces the plugin files; your saved games, wallpapers and
settings are not touched). **Remove:** delete `koreader/plugins/alaaos.koplugin` and `documents/AlaaOS.sh` on the Kindle (and
`koreader/settings/alaaos_*.lua` for saved data).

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
  alaaos/games.lua      list of games  <- add new games here
  alaaos/chess/         rules.lua, game.lua, ai.lua (plain Lua), boardwidget.lua, screen.lua
  alaaos/wallpapers.lua, wallpapers_ui.lua    sleep-screen wallpapers
  alaaos/sync.lua, sync_ui.lua, syncutil.lua, settings_apply.lua, settings_schema.json    sync with the website
launcher/AlaaOS.sh      the "Alaa OS" book
install_to_kindle.sh    copies the plugin and the book to the Kindle over Wi-Fi SSH (asks first, only adds)
make_release.sh         builds dist/alaaos-<version>.zip (what the Releases page offers)
tools/                  PC tools: make_wallpaper.py, send_wallpaper.sh, get_test_koreader.sh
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
- It applies only the settings in `alaaos.koplugin/alaaos/settings_schema.json` (8 of them), and only when you changed them on the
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
./run_tests.sh               # rules (perft), game, computer, sync safety checks (218 checks) + wallpaper tool (13 tests)
tests/ui/run_all.sh          # chess, two-player chess, wallpapers, and a full sync in a headless KOReader
```

The full-sync test needs the website repository next to this one (`../kindleos`) or `ALAAOS_SITE_DIR=/path/to/it`; it also runs a
deliberately malicious website to prove the Kindle refuses path tricks, forbidden shelves, fake sizes and unknown settings.
`run_tests.sh` also checks that the list of settings here is identical to the website's copy.

Build a release: `./make_release.sh` (creates `dist/alaaos-<version>.zip`).

## Not tested

Everything was tested on a computer with KOReader desktop and a local copy of the website. Not tested on a real Kindle: HTTPS to
Vercel, the scriptlet launch, how fast the computer plays chess on the Kindle's slower processor (its moves are time-limited, so it
plays a little weaker there), e-ink refresh behaviour, and the real power-button sleep screen.
