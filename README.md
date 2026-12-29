# MatchBox quick installer, MVM and mx-module

This repository builds the tools that put [MatchBox](https://matchbox.boxlang.io) (RUST) on a machine:

- **`install-matchbox`** installs MatchBox for your user or system wide, in the version you choose. It is the counterpart of BoxLang's `install-boxlang`.
- **MVM** (`mvm`) installs and runs MatchBox releases side by side. It stores versions under `~/.mvm` by default (`MVM_HOME` overrides this) and initializes the MatchBox runtime home at `~/.matchbox` (`MATCHBOX_HOME` overrides this). It is the counterpart of `bvm`.
- **`mx-module`** installs MatchBox modules from ForgeBox and exposes a module's `box.json` executables as commands. It is the counterpart of `bx-module`. Run a module with `matchbox module:<name> args`.

All three are MatchBox native programs. They need no Java and no other runtime.

## Install

Linux and macOS:

```bash
curl -fsSL https://raw.githubusercontent.com/ortus-boxlang/matchbox-quick-installer/main/install/install.sh | bash
```

Windows PowerShell:

```powershell
irm https://raw.githubusercontent.com/ortus-boxlang/matchbox-quick-installer/main/install/install.ps1 | iex
```

The installer installs MatchBox, MVM and mx-module for your user, and adds the `install-matchbox` command next to them. Run `install-matchbox --help` for every option.

```bash
install-matchbox                 # the latest stable release, for your user
install-matchbox snapshot        # the rolling development build
install-matchbox 1.2.3           # an exact version
sudo install-matchbox --system   # system wide, for every user
install-matchbox --force         # reinstall
install-matchbox --check-update  # is a newer release out?
install-matchbox --uninstall     # remove MVM, mx-module and the installed versions
```

To pass options through `curl`, use `bash -s --`:

```bash
curl -fsSL https://raw.githubusercontent.com/ortus-boxlang/matchbox-quick-installer/main/install/install.sh | bash -s -- --yes
curl -fsSL https://raw.githubusercontent.com/ortus-boxlang/matchbox-quick-installer/main/install/install.sh | sudo bash -s -- --system snapshot
```

| Option | Meaning |
|---|---|
| `[version]` | `latest` (default), `snapshot`, or an exact version |
| `--system` | Install for every user. Needs `sudo` on Linux and macOS, an administrator PowerShell on Windows. Running as root picks it by default. |
| `--user` | Install for the current user, even as root |
| `--force` | Reinstall an installed version |
| `--keep-existing` | Exit cleanly when MatchBox is already installed |
| `--without-runtime` | Install MVM and mx-module only |
| `--uninstall`, `--check-update` | Remove the installation, or compare it with the newest release |
| `--yes`, `-y`, `--non-interactive` | No prompts: use the recommended answers and install missing requirements |
| `--verbose` | Show the output of every step |

On a real terminal the installer shows a branded plan and asks where to install (your user or system wide) and which version. `MVM_VERSION` selects the MVM and mx-module release to download, for example `MVM_VERSION=2.0.2-snapshot`.

### Where things go

| | User install | System install |
|---|---|---|
| MVM, mx-module, MatchBox versions | `~/.mvm` (`MVM_HOME`) | `/usr/local/mvm` (`MVM_INSTALL_HOME`); `C:\MatchBox` on Windows |
| Commands | `~/.mvm/bin`, added to `PATH` by the shell initialization | Wrappers in `/usr/local/bin`; Windows: the Machine `PATH` |
| Runtime home (modules, settings) | `~/.matchbox` (`MATCHBOX_HOME`) | `~/.matchbox` for each user |

A system install also writes `/etc/profile.d/matchbox.sh`, which puts each user's module launcher folder on their `PATH` and loads the shared Bash completions. The installer creates those completion files in `/usr/local/mvm/completions` while it is privileged, so users do not need to run anything themselves.

### Requirements

MatchBox needs nothing else at run time. To install it, the Linux and macOS installer needs `curl` or `wget`. On Linux the binaries are linked against glibc, so Alpine and other musl systems are not supported. With `--yes` (or after you agree at the prompt) the installer installs a missing `curl` through `apt`, `dnf`, `yum`, `pacman`, `zypper` or `brew`. The Windows installer needs only PowerShell.

The installer adds MVM to your user PATH and installs a shell initialization script for Bash, Zsh, Fish, or PowerShell. That script exports both `MVM_HOME` and `MATCHBOX_HOME` and adds both `bin` directories to `PATH`. Completions for commands, release channels, installed versions, and flags are installed for Bash, Zsh, and Fish. On macOS it connects `.bash_profile` to `.bashrc` when needed for login Bash. Restart your shell afterward. Run `mvm doctor --fix` to install or repair shell initialization and completions.

### Environment variables

| Variable | Purpose | Default |
|---|---|---|
| `MVM_HOME` | MVM versions, cache, and current-version marker | `~/.mvm` |
| `MVM_INSTALL_HOME` | Where `--system` installs | `/usr/local/mvm` |
| `MATCHBOX_HOME` | MatchBox runtime config, logs, and modules | `~/.matchbox` |
| `MATCHBOX_BINARY` | The `matchbox` binary mx-module launchers call | the one on `PATH` |
| `MX_FORGEBOX_API` | The ForgeBox API mx-module talks to | `https://forgebox.io/api/v1` |

A value you already exported is preserved; the defaults apply only when the variable is unset.

### Shell completions

`install-matchbox` installs completion scripts for `mx-module` and `install-matchbox` next to MVM's own (Bash, Zsh and Fish; PowerShell on Windows). The generated shell initialization loads them. They complete commands, flags, the version channels, and the modules you have installed (`mx-module remove` and `update`, aware of `--local`). `mvm update` refreshes them from the release, and `mvm completion <bash|zsh|fish>` prints the completion script for `mvm` itself. The static files live in `src/completions/` and are published as `completion-<tool>.<shell>` release assets.

### What the installer shows

On a terminal the installer draws the MatchBox banner and the installation plan, asks where to install and which version, and runs each step with a spinner and the elapsed time. Downloads show a real percentage. If MatchBox is already installed, it offers to install over it, keep it, or uninstall. Every step is logged to a file that is deleted on success and kept, with its path printed, when something fails. `--verbose` prints the output of each step. Without a terminal, or with `NO_COLOR` set, the output is plain text.

## Modules with mx-module

```sh
mx-module install bx-markdown            # latest, into ~/.matchbox/modules
mx-module install bx-markdown@1.0.0 bx-ai
mx-module install --local                # the dependencies in ./box.json, into ./boxlang_modules
mx-module list
mx-module outdated
mx-module update [module ...]
mx-module remove bx-markdown --force
```

Module names, versions and launcher names must be plain names: a path such as `../bin` is refused, and a launcher name in a downloaded `box.json` that is a path is ignored. `mx-module update` downloads and unpacks the new version first and replaces the installed one only when that worked, and it only offers versions newer than the installed one, so a newer snapshot is never downgraded. `install-matchbox` tells you when the runtime it installed cannot run module commands (`matchbox module:<name>`) yet and offers `install-matchbox snapshot`.

Versions are an exact version, `be` (the newest of any kind), `snapshot`, or none for the latest. A module's `box.json` `dependencies` are installed as nested modules inside the module's own `modules/` folder. When a module's `box.json` declares `boxlang.executable` (or the `boxlang.executables` map), mx-module writes a launcher in `~/.matchbox/bin` (or `./boxlang_modules/.bin` with `--local`) that runs `matchbox module:<moduleName> "$@"`, and `remove` deletes it again. `matchbox module:<name> args` calls the module's `ModuleConfig.main( args )`. `mvm update` refreshes mx-module together with MVM.

## Use

```sh
mvm install latest
mvm list
mvm use latest
matchbox --version
mvm exec --version
mvm tui
```

Set a project version in `.mvmrc` and activate it with `mvm use`:

```sh
mvm local latest
mvm use
```

`mvm update` updates MVM itself and mx-module (stable builds track stable releases; snapshot builds track snapshots). `mvm version` shows the version, source commit, and UTC build time. In interactive terminals, MVM checks daily for a newer release in its channel and asks before updating. To update MatchBox, run `mvm install latest` and `mvm use latest`. `mvm clean` clears temporary downloads without removing installed versions. `mvm doctor` checks PATH, shell initialization, and the active installation; it also reports shell-specific completion status on Linux/macOS. `mvm doctor --fix` repairs shell initialization and completions. Other commands include `list-remote`, `current`, and `remove <version>`. `mvm help` shows the full CLI.

### Shell completions

Completions are loaded automatically from the generated shell initialization. To inspect a script directly, run:

```sh
mvm completion bash   # or zsh, fish
```

### MatchBox snapshots and verified downloads

Use `mvm install snapshot` and `mvm use snapshot` for the rolling development build. Running `install snapshot` again refreshes it when the published build ID or revision changes; an unchanged build is skipped unless `--force` is supplied. MVM keeps the `snapshot` installation slot and records its actual version, build ID, and revision in `version.json`. Version listings and `current` display that build identity.

Downloads must have published `version.json` metadata and a matching SHA-256 checksum before they replace an installation. Historical releases without this metadata cannot be newly installed. Verification uses Linux `sha256sum`, macOS `shasum`, or Windows PowerShell `Get-FileHash`.

The `mvm`, `mx-module` and completion files that `install-matchbox` and `mvm update` download are verified the way `bvm` verifies BoxLang: every release publishes an `<asset>.sha-256` file next to each asset, and a download whose SHA-256 differs is deleted and stops the install. A release that has no `.sha-256` file for an asset prints a note and continues, but only a confirmed 404 counts as "not published": a timeout or a server error stops the install, so a checksum that is temporarily unavailable never turns the check off.

## Build and test

Build with an installed MatchBox compiler, or set `MATCHBOX_BIN` to its path:

```sh
./build.sh                       # build/mvm
PROGRAM=mx-module ./build.sh     # build/mx-module
```

### Test suites

| Suite | What it covers | How to run |
|---|---|---|
| `tests/specs/*_test.sh` | The installer (arguments, user and system installs, existing installs, uninstall, requirements, UI output), completions in every shell, shell initialization, `mvm` and `mx-module` on the command line, and repository checks | `sh tests/run.sh` (builds both programs first), or one spec: `MVM_BIN=build/mvm MX_BIN=build/mx-module sh tests/specs/completions_test.sh` |
| `tests/mx-module/` | `mx-module` against a fake ForgeBox: install, nested dependencies, launchers, list, outdated, update, remove, `--local` | `MX_MODULE_BIN=build/mx-module python3 tests/mx-module/test_mx_module.py` |
| `tests/powershell/*.Tests.ps1` | The Windows installer, its completions and its encoding | `tests\powershell\run.ps1` |
| `tests/specs/MvmCliSpec.bx` | MVM against real GitHub releases (TestBox) | `./tests/integration/run.sh` |
| `tests/run-all.sh [distro]` | The shell specs in Docker on Debian, Ubuntu, Fedora, Arch and Alpine | `sh tests/run-all.sh arch` |

The specs run the installer against stand-ins for the release downloads, so they need no network and never touch your home folder. A spec that needs the real `mvm` or `mx-module` build skips itself without one. Alpine (musl) cannot run the glibc binaries: there the run proves that the installer refuses the system cleanly.

The integration suite needs MatchBox, CommandBox (to install TestBox on first run), and network access for real GitHub releases. CI also runs the suite across Linux, macOS, and Windows runners plus the container specs. Set `GITHUB_TOKEN` (or `GH_TOKEN`) when running the suite against live GitHub releases to avoid unauthenticated API rate limits.

When a push to `development` updates a promotion PR to `main`, the PR's MVM Release jobs are skipped to avoid duplicating the push pipeline. Check the `development` push run for its results; the skipped PR jobs do not test a separate merge with `main`. Other PRs and newly opened promotion PRs run normally. CodeQL runs separately.

## Releases

Pushes to `main` and `development` both run the TestBox integration suite before building native executables for Linux, macOS, and Windows. `development` uses the next version with a `-snapshot` suffix and updates that versioned prerelease on each push. `main` strips the suffix and publishes the stable version (for example, `2.0.2-snapshot` becomes `v2.0.2`). Builds include their commit and UTC build time; installers select latest stable by default, or an exact version via `MVM_VERSION`.

Stable versions are immutable: publication fails if either the release or its tag already exists, even at the same commit. The workflow reserves the stable tag before uploading assets. If publication fails after reserving the tag, investigate and explicitly resolve the incomplete release before retrying; the workflow will not overwrite it automatically. Snapshot releases remain replaceable.

After successful stable publication, CI advances `box.json` on `development` to the next minor snapshot, following BoxLang's normal release policy: `2.0.2` prepares `2.1.0-snapshot`. A development version already ahead of the released version is preserved. Promote development to main for subsequent releases; a direct main push with an already published version is rejected.

The preparation job needs permission to push to `development`, including any applicable branch-protection exception. It never force-pushes: if development changes during preparation, rerun the failed preparation job against the latest branch. The bot commit uses `GITHUB_TOKEN` and therefore does not trigger another push workflow; the next developer push publishes the new snapshot series.

Release automation runs through `.github/scripts/release.bxs` using MatchBox. Run the focused offline tests with `python3 tests/integration/test_release_workflow.py`; set `MATCHBOX_BIN` if MatchBox is not on PATH. The tests execute the script against a local HTTP server, without publishing GitHub releases.
