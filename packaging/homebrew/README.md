# Homebrew packaging

Homebrew installs from a **tap**: a GitHub repository named `homebrew-<name>` that holds formulae. For termainder that is `AswathSivan/homebrew-termainder`, with the formula at `Formula/termainder.rb`. The formula is generated for each release by `make-formula`, so it never drifts from the version in this repo.

Users then run:

```sh
brew install AswathSivan/termainder/termainder   # taps the repo and installs in one step
termainder setup
```

## Publishing a release

1. Release as usual: bump the version, update the CHANGELOG, push, and push the tag `vX.Y.Z`.
2. Get the checksum of the tag's tarball:
   ```sh
   curl -fsSL https://github.com/AswathSivan/termainder/archive/refs/tags/vX.Y.Z.tar.gz | shasum -a 256
   ```
3. Generate the formula into your clone of the tap:
   ```sh
   packaging/homebrew/make-formula X.Y.Z <sha256> > ../homebrew-termainder/Formula/termainder.rb
   ```
4. Commit and push the tap repository.

The first time, create the empty `homebrew-termainder` repository on GitHub first.

## Trying it before you publish

Homebrew only installs formulae that live in a tap, so use a throwaway local one. The tag must already be pushed, because the formula downloads its tarball.

```sh
brew tap-new aswathsivan/local
packaging/homebrew/make-formula X.Y.Z <sha256> > "$(brew --repository aswathsivan/local)/Formula/termainder.rb"
brew install aswathsivan/local/termainder
brew test aswathsivan/local/termainder
brew audit --strict --new aswathsivan/local/termainder
termainder setup --dry-run
# clean up
brew uninstall termainder && brew untap aswathsivan/local
```

## Why it is built this way

- **No build step and no dependencies.** termainder is shell, awk and a little JavaScript for macOS's own `osascript`, so the formula only copies files.
- **Files stay in `libexec`.** Homebrew links any `lib/` folder in the install folder into its own shared `lib/`, which would put our `*.zsh` files there. In `libexec` nothing is linked, and only `bin/termainder` is symlinked into the Homebrew `bin`.
- **Stable paths.** The install folder is versioned (`Cellar/termainder/0.3.0/libexec`) and an upgrade replaces it. `termainder setup` writes the permanent `opt/termainder/libexec` path into the Claude hooks, and the `.zshrc` line runs `termainder init zsh`, so neither breaks on `brew upgrade`.
- **No signing needed.** Files installed by `brew` are not quarantined, so there is no "unidentified developer" warning, and no paid Apple account is involved.
