<div align="center">
	<div>
		<picture>
			<img src=".github/assets/app-icon@256x256.png" alt="Brewpdate logo" height="128" width="128">
		</picture>
	</div>

<h1>Brewpdate</h1>

<p>Keeps Homebrew up to date from the menu bar, in the spirit of <a href="https://github.com/zkokaja/Brewlet">Brewlet</a>.</p>

<p><a href="https://github.com/MatzeKitt/brewpdate-app/releases/latest/download/Brewpdate.dmg"><img src=".github/assets/download-for-macos.svg" alt="Download for macOS" height="80" width="208"></a></p>

<p align="center"><img src=".github/assets/brewpdate-update.png" alt="Update tab with a list of all Homebrew packages with outstanding updates. Each with a checkbox to enable/disable it for an update" height="526" width="380"> <img src=".github/assets/brewpdate-services.png" alt="Services tab in Brewpdate to start, stop or restart services installed by Homebrew." height="526" width="380"></p>
</div>

## Features

- **Menu bar only**: no Dock icon, no window. The mug in the menu bar fills up when updates are available, with translucent update arrows in it that turn while updates install.
- **Updates**: lists every outdated formula and cask with its installed and new version. All of them are checked to start with; uncheck the ones to leave alone, or use **Select all** to check or uncheck them all at once. **Update** upgrades the checked packages and shows Homebrew's output as it runs. Pinned formulae are listed but can't be checked, as `brew upgrade` skips them.
- **Services**: lists the services of all installed formulae with their state (running, stopped, not started, scheduled, error with its exit code) and starts, stops and restarts them.
- **Checks on a schedule**: every 1, 3, 6, 12 or 24 hours, and right away after waking from sleep when a check fell due meanwhile. Each check runs `brew update` first (can be turned off) and then `brew outdated`. ⌘R in the menu checks right away.
- **Installs updates automatically** if you like (Settings → Install updates automatically): after each check, scheduled or with ⌘R, and right when you turn it on, Brewpdate upgrades the checked packages and tells you in a notification what it installed and what failed (see Notifications). Packages you uncheck stay unchecked, also after a relaunch, and are left alone.
- **Notifications** about new updates, once per package and version, and, if you like, when automatic updates start and finish. Each can be turned off in Settings → Notifications.
- **Casks that update themselves**, like most browsers, are left out unless Settings → Include casks that update themselves is on (`--greedy`).
- **Password prompts**: some cask installers need an administrator. Homebrew then asks for the password in a dialog instead of a terminal.
- Opens at login if you like, in English and German, and updates itself with [Sparkle](https://sparkle-project.org).

## Requirements

- macOS 26 or later
- [Homebrew](https://brew.sh) in `/opt/homebrew` or `/usr/local`
- To build: Xcode 27 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen)

## Build and run

```sh
make run
```

That generates the Xcode project from `project.yml`, builds, and launches `build/DerivedData/Build/Products/Debug/Brewpdate.app`. `make test` runs the tests of `Packages/BrewpdateKit`, which holds everything that talks to `brew`. `make help` lists the rest.

A fresh clone signs ad-hoc. Then macOS asks for the notification permission again after every rebuild, as each build looks like a different app. To avoid that, copy `Config/Signing.local.xcconfig.example` to `Config/Signing.local.xcconfig` and fill in your team.

### Trying it with updates that aren't there

```sh
make demo
```

That relaunches a Debug build with `Tools/fake-brew` in place of `brew`: eleven outdated packages, one of them pinned, and eleven services in every state. Upgrades and service changes only pretend, and are remembered until the next `make demo`. `make run` goes back to the real Homebrew.

A Debug build takes the stand-in's path from `BREWPDATE_BREW`. Release builds ignore the variable.

### Taking the screenshots

```sh
make screenshots
```

That takes the two screenshots at the top of this page again, in English, in dark mode and with the data of `Tools/fake-brew`, and saves them in `.github/assets`. The menu opens by itself for a few seconds; don't click elsewhere meanwhile, as that closes it. It needs macOS 27, but no permissions, and leaves a running Brewpdate and its settings alone.

## How it works

Brewpdate runs the `brew` command line tool and reads its JSON output (`brew outdated --json=v2`, `brew services list --json`). It isn't sandboxed, and can't be: a sandboxed app passes its sandbox on to every process it starts, and `brew` has to write to `/opt/homebrew`, its caches and `/Applications`. So it can't ship on the Mac App Store.

An app started from the Finder gets almost no environment from the user's shell. Brewpdate runs `brew` with a `PATH` that has Homebrew's own `bin` and `sbin` first, and with `HOMEBREW_NO_AUTO_UPDATE` set, as checks run `brew update` themselves. Other `HOMEBREW_*` variables from your shell profile don't apply.

Cask installers that need an administrator run `sudo`, which has no terminal to ask on. Brewpdate sets `SUDO_ASKPASS` to `askpass` in its bundle, so Homebrew runs `sudo -A`, which shows a password dialog instead.

## Crash reports

When Brewpdate crashes, it sends a report to the developer the next time it starts, so the crash can be fixed. To turn that off, turn off Settings → Send crash reports.

The reports go to `rustrak.kittmedia.com`, the developer's own server. It runs [Rustrak](https://rustrak.dev), an open source error tracker, so no third party receives them. The app creates them with the [Sentry SDK](https://github.com/getsentry/sentry-cocoa).

A report contains:

- where in the code the app crashed, and what its other threads were doing at that moment
- the error message, and the file paths of the app and the system libraries it uses (on a Mac, these contain your user name if the app is in your home folder)
- the version of the app and when it was started
- the device model, the system version, the region setting and the memory

It contains no account and no ID of you or your device. As with every connection, the server sees the IP address the report comes from. Nothing is sent unless the app crashes: no usage statistics, no network requests and no screenshots.

For development: [`CrashReporter.swift`](App/CrashReporter.swift) is the same in all of the developer's apps, and [`CrashReporterDSN.swift`](App/CrashReporterDSN.swift) names the Rustrak project the reports go to, one per app and platform. Debug builds report nothing, unless they get a DSN in the environment variable `CRASH_REPORTER_DSN`. Then `kill -SEGV <pid>` makes a report to try it with. Crashes aren't reported while a debugger is attached.

## Releasing

Pushing a version tag builds, signs and publishes a release:

```sh
git tag -a v1.0.0 -m "First release"
git push origin v1.0.0
```

`.github/workflows/release.yml` builds the app with the tag's version, signs it with Developer ID, notarizes it, and publishes a GitHub release with the app in a disk image and the Sparkle appcast. The workflow lists the secrets it needs.

Updates are signed with the Sparkle key in the login keychain under the account `brewpdate`; its public key is `SUPublicEDKey` in `project.yml`. The workflow takes the private key from the `SPARKLE_PRIVATE_KEY` secret. To set it:

```sh
generate_keys --account brewpdate -x sparkle-private.key   # from Sparkle's bin directory
gh secret set SPARKLE_PRIVATE_KEY < sparkle-private.key
rm sparkle-private.key
```

Keep the key: installed apps reject any update signed with another one.
