# KindleOS ideas

Started 2026-12-02. Status: **built** / planned. Effort is a rough guess (S small, M medium, L large).

## Built
- Terminal (own VT100/xterm emulator, key row, copy, "Copy and send to website") - 0.6.4 to 0.6.6
- Full repaint when a screen opens - 0.6.5
- Weather tile with a 5-day forecast (website fetches it) - committed, not yet released
- TV remote for Android TV / Google TV (pairing + keys, tested against a fake TV only) - built, not yet released; needs a try on a real TV

- Tools tile: calculator, unit converter, days between dates, spin the wheel, screen refresh settings - 0.6.7
- Terminal tabs that keep running when the terminal is hidden - 0.6.7

## Website + Kindle (the website syncs to the Kindle)
- Read later: paste a link on the website, it becomes a clean book on the Kindle (M)
- Text-only browser: the website fetches pages and strips scripts; the Kindle shows plain text with links (M)
- Highlights to the website: highlights and notes from books on a website page, export (M)
- Prayer times: next prayer on the swipe-down panel, next to the weather (S)
- Daily sleep screen: date, weather, next prayer, to-do or a quote (S-M)
- To-do list that syncs both ways, like Notes (S)
- Daily digest: a morning book with news, weather and to-dos (M)
- Currency converter with rates fetched by the website (S)
- Shopping list shared with the phone (S)
- File sender: Kindle file to website and back (M)
- Backup of notes and settings to the website (S)
- Book queue: "what to read next" list on the website and the Kindle (S)

## Reading
- Reading goals and streak on the home screen (S)
- Word of the day, Arabic or English, on the sleep screen (S)
- Quran and adhkar reader with bookmarks and a daily wird tracker (M)
- Reading stats tile: pages today, streak, time (S)
- Offline encyclopedia (Wikipedia copy) if storage allows (M)

## Everyday tools
- Timer / Pomodoro (needs the screen kept on) (S)
- Stopwatch (S)
- Habit tracker, tap a box per day, synced (M)
- Countdowns: exam, trip, Ramadan (S)
- Date calculator, Hijri calendar, Qibla direction (S-M)
- Wi-Fi password QR code for guests (S)
- System tile: battery, storage, memory (S)

## Terminal and tech
- SSH bookmarks, one tap to connect to the PC or a server (S)
- Saved commands: tap-to-run buttons (S)
- Claude Code from the PC, used from the Kindle terminal over SSH (needs the PC on)

## Games (fit e-ink: no fast movement)
- Sudoku, Connect 4, Minesweeper, 2048, dominoes (S-M each)
- Arabic Wordle, Arabic crossword (M)
- Chess puzzle of the day (S-M)
- Quiz for group nights, like Mafia (M)

## Fun
- Photo frame: a daily image as the sleep screen (S)
- Finger drawing saved to the website (M)

## Not possible or not worth it
- Claude on the Kindle itself: needs an API key (the Pro plan cannot be used by other programs), and Claude Code 2.1.280 needs a 64-bit CPU and 4 GB
- Video, music: screen and CPU too slow

## More ideas (2026-12-02, second batch)

### Reading
- Offline Arabic-English dictionary lookup, with a word history that syncs as a vocabulary list
- Flashcards (spaced repetition) made from words you looked up
- Reading time left in the chapter and in the book
- "Finished books" log on the website, with a one-line summary per book
- Manga mode tile: applies the best settings in one tap (right-to-left, crop margins)
- Series tracker: manga you follow, with the last chapter you read
- Bedtime mode: dark mode and dim light at a set time
- Quote cards: highlights shown as the sleep screen
- Yearly reading challenge with a progress bar
- Shared recommendation list, as a page on the website
- Large-print quick toggles tile
- Library search by title or author, with Arabic

### Website and phone
- Send text from the phone to the Kindle and back (remote clipboard)
- Send links from the phone to open on the Kindle later
- Email attachments forwarded to the Kindle through the website
- Weekly reading report on the website
- Calendar feed (.ics): today's events on the status panel
- Five-day forecast page
- Battery and storage history on the website
- Commands queued from the website: sync now, change wallpaper
- Shared family notes board
- Task inbox on the website that the Kindle ticks off

### Small tools
- Percentage, tip and bill-splitting calculator
- Loan / installment calculator
- World clock and time zone converter
- Days between two dates
- Number base converter (binary, hex) for terminal users
- Cheat sheets: Linux, git, vi, searchable
- Password generator, dice, coin flip, random picker
- Scoreboard for game nights
- Recipe viewer with ingredient scaling
- Medication / vitamin daily checklist
- Expense tracker with a monthly total
- Digital tasbih counter with a daily count

### Terminal and tech
- Network tools: ping, IP address, signal strength
- File manager tile with copy, rename, delete and storage view
- Diagnostic log viewer and export to the website
- Scripts folder with tap-to-run
- One-tap SSH to the PC (key setup helper)
- Terminal themes, font choice, search in the output
- Several terminal tabs
- Push text from the PC to the Kindle screen (second screen for text)
- Check whether a USB (OTG) keyboard works

### Customize KindleOS
- Choose the order of home tiles and hide some, from the website settings
- Per-book setting presets applied automatically (manga, novel, PDF)
- Sleep screen from the cover of the book you are reading
- Wallpaper schedule by day or time
- Refresh policy per screen to reduce ghosting
- Arabic translation of KindleOS itself
- Gesture shortcuts: swipe a corner to open the terminal or calculator

### Games and fun
- Tic-tac-toe, battleship (pass the Kindle), word search in Arabic, memory match, 15-puzzle
- Spin the wheel, conversation cards for gatherings, charades prompts

### Study
- Periodic table viewer
- Multiplication practice
- Quran memorization test: hide words and recall
- Arabic grammar flashcards
- Typing practice on the on-screen keyboard
- Study planner with exam countdown

## More ideas (2026-12-02, third batch)

### Tools tile additions
- Stopwatch with lap times and a big countdown timer
- Matrix / equation solver (quadratic, 2x2 and 3x3 systems)
- Graph plotter: draw y = f(x) with the calculator's parser
- Statistics: paste numbers, get mean, median, standard deviation
- Ruler: the screen as a real ruler in cm and inches (PW4 is 300 ppi)
- Morse code translator, text to Morse and back
- Roman numerals and Arabic-Indic digit converter
- Zakat calculator
- Inheritance (mawarith) share calculator
- Age calculator in Hijri and Gregorian

### Reading
- "Continue reading" big tile with the cover and percent of the last book
- Auto page-turn (hands-free reading) with a set delay
- Bookmark export: all bookmarks of a book as a note on the website
- Random highlight shown each time KindleOS home opens
- Reading sessions log: start time, end time, pages, as a chart on the website
- Book notes template: characters, quotes, rating, filled while reading

### Terminal
- Snippets bar: your own buttons above the key row (ls, cd .., git status)
- Command history search with a tap
- Save terminal output to a file or a note with one button
- Font size buttons (A- / A+) in the terminal menu
- Long-press a key to repeat it (arrows, backspace)
- Run a script on boot or when Wi-Fi connects

### Website and sync
- Kindle status page: battery, last sync, current book, live on the website
- Find my Kindle: last seen time and Wi-Fi name
- Upload a book on the website, it appears on the Kindle at the next sync
- Two-way calendar: add an event on the website, see it on the home screen
- Share a note publicly with a link

### System
- Battery saver profile: Wi-Fi off, longer refresh, light off in one tap
- Screenshot button that sends the picture to the website
- Storage cleaner: find big files and old KOReader caches
- Crash/log reporter that uploads the last error to the website
- Lock screen PIN for KindleOS (kids mode)
- Kids mode: only allowed books and games

### Games
- Solitaire (klondike), Nonograms (picross), Kakuro, Mastermind
- Hangman in Arabic and English
- Daily puzzle tile: one new puzzle every day, streak on the website
- Two-player word game on one Kindle (pass and play)
