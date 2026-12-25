# harness-init

[Tiếng Việt](README.md) | English

harness-init is a skill for [Claude Code](https://claude.com/claude-code) that sets up a **harness** for a repo, so that agents can do long-running work without losing direction. The harness includes `AGENTS.md`, docs, `feature_list.json`, `init.sh`, a task workflow, session handoff, check scripts, subagents, and a goal loop.

The skill reads the repo first, proposes suitable modules, and asks you to confirm everything in one round. Only then does it create files.

The content of the skill, including the playbook and the changelog, is in Vietnamese.

## Install

To install the skill, clone the repo:

```bash
git clone https://github.com/anhltsefpt/harness-init.git ~/.claude/skills/harness-init
```

Use this exact path, because the skill calls its scripts from there. The skill requires `bash`, `git`, and `python3`. M8, M9, and M10 (mobile only) also require Xcode, Maestro, and Node 22 or later.

## Update

1. Get the latest version of the skill:

   ```bash
   git -C ~/.claude/skills/harness-init pull
   ```

2. In each repo that already has a harness, open Claude Code and enter the following command:

   ```
   /harness-init update
   ```

The skill compares the version that the repo uses (recorded in `.harness-version`) with the latest version and shows you a preview. It then merges the new content and keeps your customizations. If there is a conflict, the skill leaves that part unchanged and reports it.

Automatic merging applies to M2, M5, M7, M8, M9, and M10. For the other modules, read the diff and edit the files manually.

For the changes in each version, see the [changelog](CHANGELOG.md).

## Use the skill

In your repo, open Claude Code and enter the following command:

```
/harness-init
```

To choose the modules up front, list them in the command: `/harness-init M1 M2 M5`.

## Modules

The following table describes each module and when you need it:

| Module | Contents | When you need it |
|---|---|---|
| M1 · Foundation | Rules, docs, feature list, `init.sh` | Any project where an agent does more than one task |
| M2 · Session handoff | Resuming work after an interruption | Work that spans multiple sessions, machines, or agents |
| M3 · Scope and continuity | One feature at a time, progress, checklist | Multiple features that depend on each other, or agents that often go beyond the scope |
| M4 · Observability and guardrails | Structured logs, architecture check scripts | Silent data errors, or architecture boundaries that are often broken |
| M5 · Task workflow | Sizing, planning, reproduction, review, check gates | Any project where an agent changes code |
| M6 · Long-term quality | Benchmarks, cleanup, quality doc | Long-lived projects that need performance or quality tracking |
| M7 · Autonomous loop | Goal, check command, automatic stop (requires M5) | Repeated or scheduled work that nobody monitors |
| M8 · **Mobile only** | Running the real app on a simulator, screenshots on two devices, Maestro flows, event comparison, five purchase scenarios (requires M5) | Only Expo mobile apps that run on iOS. Skip for backend and web. |
| M9 · **Mobile only** | App Store release: upgrade test without data loss, TestFlight, submission for review, phased release (requires M8) | Only Expo iOS apps on the App Store. Skip for backend and web. |
| M10 · **New mobile apps only** | Design: the user chooses reference apps and mock-ups before coding, a script enforces the color, typography, and icon rules, and an agent reviews screens as a first-time viewer (requires M8) | New Expo iOS apps that are starting on their UI. Skip for existing apps, backend, and web. |

For a quick overview, see the one-page summary [tom-tat.html](tom-tat.html) (in Vietnamese). For the details of each module, see [playbook.html](playbook.html). GitHub only shows the source of these two files, so download them and open them in a browser.

## Run the tests

To test the skill, run the following scripts:

```bash
bash scripts/test-m5.sh
bash scripts/test-m2m7.sh
bash scripts/test-m8.sh
bash scripts/test-m9.sh
bash scripts/test-m10.sh
bash scripts/test-story.sh
bash scripts/test-update.sh
```

The scripts run in temporary repos and don't touch your projects.

## Credits and license

This project is based on the [learn-harness-engineering](https://github.com/walkinglabs/learn-harness-engineering) course by WalkingLab (MIT).

harness-init is released under the [MIT License](LICENSE).
