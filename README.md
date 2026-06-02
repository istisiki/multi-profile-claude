# multi-claude

Run more than one Claude account on the same Mac, both the Desktop app and the Claude Code CLI. Work, personal, a couple of clients, whatever you need. Each one is fully isolated: its own login, chats, settings, and MCP setup.

It's just a bash script. No npm, no jq, nothing that talks to the network. If you want to know what it does before trusting it, read `lib/`. It's small.

## Your existing Claude is safe

This was the whole point for me, so it's worth saying up front. The tool never writes to or deletes either of your default Claude folders:

- `~/.claude` (Claude Code)
- `~/Library/Application Support/Claude` (Claude Desktop)

There's a guard that flat out refuses to touch those paths, and a test that proves it. New profiles live in their own folders next to the originals.

The only file it actually edits is your `~/.zshrc`, where it keeps a little block of aliases. It backs that up before the first edit, and there's a test checking that adding then removing a profile leaves the file exactly as it was.

If you want extra peace of mind, run `multi-claude backup` first. It tucks a copy of `~/.claude` and `~/.zshrc` into `~/multi-claude-backups`.

## Install

```sh
git clone https://github.com/istisiki/multi-profile-claude ~/code/multi-profile-claude
cd ~/code/multi-profile-claude
./install.sh
```

That symlinks `multi-claude` onto your PATH. Then make a profile:

```sh
multi-claude add work
```

It asks before it changes anything.

## How to launch after install

This is the part you'll actually use day to day. Say you made a profile called `work`. Your original `claude` command and original Claude.app still open your existing account, exactly like before. The new profile launches on its own, so the two never step on each other.

### Claude Code (terminal)

The alias landed in your `~/.zshrc`, so load it once:

```sh
source ~/.zshrc      # or just open a new terminal tab
```

Then from any project:

```sh
claude-work          # the "work" profile
claude               # still your original account
```

First time you run it, do `/login` inside Claude Code and sign in with that profile's account. It stays logged in after that.

More profiles work the same way: `claude-personal`, `claude-client-acme`, and so on. Run them in different terminal tabs and they don't interfere with each other.

### Claude Desktop (app)

`add` built you a launcher at `~/Applications/Claude Work.app`. Open it however you like:

- double-click it in Finder
- drag it to your Dock once, then click it from there
- or `open ~/Applications/"Claude Work.app"`

Your normal Claude.app in `/Applications` keeps opening your existing account.

One thing for the first sign-in: quit any open Claude window first (Cmd+Q), then launch the new one, then sign in. Claude's sign-in link gets routed to whatever's already open, so if two are running the login can land on the wrong account. Once you're signed in you can have both open at the same time and Cmd-Tab between them.

### Quick reference (profile named `work`)

| | How to launch | Account |
|---|---|---|
| Code, original | `claude` | your existing |
| Code, work | `claude-work` | work |
| Desktop, original | Claude.app or the Dock | your existing |
| Desktop, work | `~/Applications/Claude Work.app` | work |

Forgot what you set up? `multi-claude list` shows every profile with its alias and launcher path. `multi-claude status` checks they're all still wired up.

## Commands

```sh
multi-claude add <name>             # new profile (Desktop + Code)
multi-claude add <name> --code-only
multi-claude add <name> --desktop-only
multi-claude add <name> --no-seed   # start the Code profile empty
multi-claude list
multi-claude status
multi-claude remove <name>          # keeps your data unless you confirm deleting it
multi-claude backup
```

## How the isolation works

A bit of detail, partly so you can trust it.

**Claude Code** reads everything from `CLAUDE_CONFIG_DIR`. Each profile gets `~/.claude-<name>` and an alias that points at it:

```sh
alias claude-work='CLAUDE_CONFIG_DIR="$HOME/.claude-work" claude'
```

Your login lives in the macOS Keychain, keyed to that folder, so a fresh profile starts logged out. When you seed a profile it copies your setup (skills, plugins, MCP, CLAUDE.md, settings) but not your login, and not your history, projects, or sessions. You get your tools without dragging your current account or old chats along.

**Claude Desktop** is an Electron app, so it takes `--user-data-dir`. Each profile gets its own data folder and a clickable launcher app, built with `osacompile`, which already ships with macOS. Desktop profiles always start clean, so you just sign in once.

## Tests

```sh
bash test/run.sh
```

Runs against a throwaway `$HOME` in a temp folder, so it can't touch your real setup even if it tried.

## Heads up

macOS only. The Desktop side leans on `--user-data-dir` and `.app` launchers, which are Mac things. The Code side would probably work anywhere `CLAUDE_CONFIG_DIR` does, but I only built and tested this for Mac.
