# LifeRPG

An iPhone app that turns everyday life into an RPG, with character stats, quests, habits, skills and rewards for real tasks. It is built with SwiftUI and Foundation, and keeps all progress on the device.

## Where things are

| Path | Contents |
| --- | --- |
| [ios/](ios/README.md) | The iPhone app, its tests and a guide to its features |
| [AGENTS.md](AGENTS.md) | Architecture, build, simulator and signing instructions |
| [character-design.md](character-design.md) | Character, quest, trait and reward design |
| [progression.md](progression.md) | Skill and class progression design |

## Run

Open `ios/LifeRPG.xcodeproj` in Xcode, select the shared LifeRPG scheme and run it on a simulator or a connected iPhone. See [AGENTS.md](AGENTS.md) for command-line builds and tests.

## Saves from the retired website

LifeRPG began as a browser app called Quest, which has been removed from this repository. The iPhone app still imports its backups: export one from the website's **Backups** page, then open **Settings → Backups** on the iPhone. Its source remains in the Git history up to commit `3fb19f6`.
