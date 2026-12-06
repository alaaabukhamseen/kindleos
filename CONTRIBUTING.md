# Contributing to KindleOS

Ideas, bug reports and code are welcome. This is a small personal project, so one thing up front:

**The maintainer (@alaaabukhamseen) decides what goes in.** Every suggestion and every pull request gets a yes or a no, and a "no" is
not personal. It usually means the change does not fit the project, is too big to keep safe, or I cannot test it. Nothing is merged
without my approval, and you do not need to ask for permission to suggest something.

## Suggest an idea or report a bug

Open an [issue](https://github.com/alaaabukhamseen/kindleos/issues/new/choose). There is a form for each.

- **Idea:** say what you want to do on the Kindle and why. A picture or a sketch helps. There is a list of ideas in
  [IDEAS.md](IDEAS.md); check it first, then say which one you would like or add your own.
- **Bug:** give your Kindle model, firmware version, KindleOS version (bottom of the home screen) and the steps that cause it.
  **Never paste passwords, website addresses, your update key or private notes.**

## Add something yourself

1. **Open an issue first** for anything bigger than a small fix, so you do not spend time on something I will say no to.
   Wait for a "yes, go ahead".
2. Fork the repository, make your change on a branch, and open a pull request.
3. Keep it to **one thing per pull request**. Small is easier to say yes to.

## The rules

A pull request is accepted only when all of this holds:

- **The tests pass.** Run `tools/get_test_koreader.sh` once, then `./run_tests.sh` and `tests/ui/run_all.sh` (see the README). New
  logic comes with a test. Game rules and calculations go in plain Lua files that are tested without KOReader.
- **No private information.** No passwords, tokens, keys, real names, addresses, IP addresses or Wi-Fi names, in the code, tests,
  screenshots or commit messages.
- **Safe by default.** No new network calls, no tracking, no analytics, and nothing that installs or runs code on its own. Anything
  that reads from the internet must check what it receives. Nothing may delete or overwrite the reader's books.
- **Security files get extra scrutiny.** Changes to `update.lua`, `updatecore.lua`, `net.lua`, `settings_apply.lua`,
  `install_to_kindle.sh`, `publish_update.sh` and `tools/sign_update.py` need an issue and a clear reason first. I may refuse them even
  if they work.
- **Small and fast.** An update zip must stay under 5 MB (the Kindle refuses bigger ones). No big libraries, fonts or images
  without asking.
- **Made for e-ink.** No fast animations or constant redraws; use the full-refresh settings in `refresh.lua` the way the other
  screens do. Text must be readable at the Kindle's size.
- **Same look and language.** Match the existing screens. New text is English; Arabic is welcome where a screen already supports it.
- **Honest descriptions.** In the pull request, say what you tested and on what. If you only tested on a computer and not on a Kindle,
  say so.
- **License.** By sending a pull request you agree your work is released under the project's [MIT license](LICENSE).

## What happens next

I read it, and I may ask for changes. Then I say **yes** (merge) or **no** (closed, with a short reason). I do not promise a reply
time. Only I publish releases; contributors cannot sign or publish updates.

Be kind. Rude or spammy issues and pull requests are closed without reply.
