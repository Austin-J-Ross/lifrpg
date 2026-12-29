# LifeRPG for iPhone

Open `LifeRPG.xcodeproj` in Xcode. The shared LifeRPG scheme includes unit and UI tests. See the repository's [development instructions](../AGENTS.md) for build, simulator and signing procedures.

## Repository audit

The web app stores version 2 JSON locally and migrates version 1 saves. Its reducer manages classes, skills, quests, habits, profile, physical and mental logs, life costs and shopping. Class XP starts at 500 per level and the requirement rises by 200. Skill XP starts at 100 and grows by 50% per level, rounding each requirement up. Quest sizes award 25, 50, 100, 200 or 400 XP and apply 1, 2, 4, 8 or 16 HP of daily damage per selected domain. Habits create a new task due the following day. Domain healing occurs at 7 a.m. local time.

The native app uses the same JSON field names and supports importing web backups, including the version 1 fixture. Exported version 2 files can be imported by the web app. Portraits are embedded in the JSON. Completion recordings and error logs are stored separately and are not included in character backups, as in the web app.

Capacitor was considered for code reuse. SwiftUI was selected for native iPhone navigation, file handling and badge integration, with no JavaScript runtime or package installation required to build. The offline app uses the included shopping catalog and manual prices. Online price lookup and external web links are unavailable in the native interface.

## Siri and Shortcuts

Open the Home menu and choose **Siri & Shortcuts** to see the phrases and open the app’s actions in Shortcuts. Create at least one class before adding tasks.

- “Siri, create a new quest in LifeRPG” or “Siri, LifeRPG quest time”
- “Siri, add a habit in LifeRPG”
- “Siri, show my quests in LifeRPG”

For “Siri, new quest” on the signed iPhone build, choose **Save New Quest to Files**, open the exported file in Files and add it to Shortcuts with its original name. The signed template uses Ask for Input followed by the Create Quest action for `com.lifrpg.quest`. It contains no character data.

Give Siri the title when prompted. With multiple classes, choose one when asked. The creation actions default to General, today, Medium (100 XP) and the selected class’s domain. Shortcuts can supply an existing skill name, due date, class and size. The summary returns the total and up to five active tasks ordered by deadline. These actions require authentication and use the same local store as the interface.

## Screenshots

The populated screenshots use a disposable sample character.

- [Home](Screenshots/sample-home.jpg)
- [Classes](Screenshots/sample-classes.jpg)
- [Quests](Screenshots/sample-quests.jpg)
- [Empty home](Screenshots/empty-home.jpg)

- [Experience gain](Screenshots/award.jpg)
- [Level up](Screenshots/level-up.jpg)
