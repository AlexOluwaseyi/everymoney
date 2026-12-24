# EveryDay Mo

Know every day if you are gaining or losing: a personal money tracker built
around pay cycles, with brought-forward and carried-forward balances.

This repository has two versions:

| | What | Where |
|---|---|---|
| **New** | A Flutter app for Android, iOS and the web: multiple accounts and transfers, cycles that start when your salary lands, balancing the books, budgets, goals, investments and a plan for the next cycle. | [`app/`](app/) (see [app/README.md](app/README.md)) |
| Original | A single-page web app (`index.html`), with its icons and manifest. | repository root |

Data from the original can be brought into the new app: in the original, go
to Settings → Copy backup; in the new app, go to More → Data & backup →
Paste a backup.

Everything stays on your device; neither version sends your data anywhere.

## Releasing

Changes in each version are in [CHANGELOG.md](CHANGELOG.md).

1. **Bump the version** in `app/pubspec.yaml`. In `0.2.0+2`, `0.2.0` is the
   version and `2` is the build number. Raise the build number every time.
2. **Update the changelog:** move what's under Unreleased into a section for
   the new version, with the date, and update the links at the bottom.
3. **Merge to `dev`** once the checks pass. If anything in `app/` changed, this
   also publishes the web app to GitHub Pages.
4. **Tag the merge commit** as `v` plus the version, without the build number.
   Check that the version there matches the tag first:

   ```sh
   git fetch origin
   git show <commit>:app/pubspec.yaml | grep '^version:'
   git tag -a v0.2.0 <commit> -m "EveryDay Mo 0.2.0"
   git push origin v0.2.0
   ```

5. **Publish the release** with that version's changelog section as the notes:

   ```sh
   gh release create v0.2.0 -R AlexOluwaseyi/everymoney --verify-tag \
     --title "EveryDay Mo 0.2.0" --notes-file notes.md
   ```

To build the Android app, see [app/README.md](app/README.md).
