# LifeRPG for iPhone

Open `LifeRPG.xcodeproj` in Xcode. The shared LifeRPG scheme includes unit and UI tests. See the repository's [development instructions](../AGENTS.md) for build, simulator and signing procedures.

## Origins and save compatibility

LifeRPG began as a browser app, now retired. It stored version 2 JSON locally and migrated version 1 saves. Its rules, listed here, still apply to imported saves where later sections do not replace them. Class XP starts at 500 per level and the requirement rises by 200. Skill XP starts at 100 and grows by 50% per level, rounding each requirement up. Quest sizes award 25, 50, 100, 200 or 400 XP and apply 1, 2, 4, 8 or 16 HP of daily damage per selected domain. Habits create a new task due the following day. Domain healing occurs at 7 a.m. local time.

The native app uses the same JSON field names and supports importing web backups, including the version 1 fixture. Portraits are embedded in the JSON. Completion recordings and error logs are stored separately and are not included in character backups.

Capacitor was considered for code reuse. SwiftUI was selected for native iPhone navigation, file handling and badge integration, with no JavaScript runtime or package installation required to build. Existing shopping items and prices are preserved in backups, even though the shopping list is no longer shown on iPhone. Online price lookup and external web links are unavailable in the native interface.

## Navigation and saves

The bottom bar has **Home**, **Physical**, **Mental**, **Financial** and **Rewards**. The three domain buttons open their respective stats, even when health is critical. The Home menu contains **Assets**, **Quests**, **Siri & Shortcuts**, **Settings** and **About**. Open **Settings** to change the HUD, profile, completion sound or badge, or to view the error log. **About** shows the build number and build time. Every build gets a new number, so you can check that an update reached the phone. It also lists what changed in the last three versions. **Settings → Backups** lets you export or restore progress. LifeRPG saves locally and excludes its data directory from iPhone backups.

Tap a health bar or open the corresponding domain on the character sheet. The Physical and Mental pages show the bar, three things to log, and **Stats** and **History**. The question mark opens what is behind the number. History draws one chart at a time over 28 days, and tapping a day lists what was logged, with a button to delete a mistake. Until HP and MP are modelled, as described below, 5 points are restored at 7 a.m. local time. When HP or MP is critical, tapping that bar on Home opens recovery. The character sheet still opens that domain’s settings.

## Health points from food and exercise

From the first meal or exercise on, HP is modelled. Quest damage, habits, healing quests and daily healing no longer change it.

`HP = (food + exercise) / 2`, over the last 28 days. A half with nothing logged is left out. Below 50, Home shows the recovery card.

- **Food** grades five foods on the 45 points of the Healthy Eating Index 2020 that they can show, scaled to 100: fruit 10, green 10, meat 5, bread 10 and sweet 10. The amounts that earn full marks scale with the calories a day. Only days with a meal count, and today is judged on what has been eaten so far. Water and calories are shown but don't move HP.
- **Calories a day** are the resting calories of Mifflin and St Jeor (1990), times 1.2 for everyday moving, plus the exercise logged over the last 28 days as a daily average. Exercise counts `(MET − 1.2) × kg × hours`, with 2.5, 4 and 6.5 MET for light, moderate and hard effort. **Physical → Stats → Weight goal** adds a target weight and a pace of up to 2 lb a week, 1 lb until you choose one. Each pound a week moves the calories by 500 a day, never below 1,500 for men or 1,200 for women when losing. The food targets and the food score scale to the result (`CaloriePlan` in `Core/Body.swift`).
- **Exercise** uses the activity points of Life's Essential 8, with straight lines between 0, 30, 60, 90, 120 and 150 minutes a week (0, 40, 60, 80, 90 and 100 points). Effort of 5 or 6 out of 10 counts once, 7 or more counts double and less than 5 doesn't count.

Injuries and illnesses are status effects. They don't change HP. The character sheet shows the current ones, and **Physical → Hurt or sick** keeps each one's part, severity, dates and notes, also after it clears, as a record for a doctor.

**Physical → Food** builds a meal on a 6 inch plate. `Core/Plate.swift` turns grams into pieces of realistic size and places them. Each slider ends at a normal serving, and the plus button carries on past it in 5 g steps, or half cups of water. **Exercise** and **Hurt or sick** sit beside it. **Hurt or sick** has a 3D body: drag sideways to turn it, pinch to zoom and tap one of its 36 parts. While it faces you, the chest and belly turn see-through and show six organs to tap. `scripts/sculpt_body.py` makes the body and writes `Resources/body.mesh`. Entries from the earlier body map and status log are copied to Hurt or sick once, when a save is opened. The originals, the earlier daily log and the journal stay in the save, unread. Launch the Debug build with `--demo-screenshot --demo-physical --screen-physical` for an example.

## Mental points and check-ins

From the first check-in or recorded night on, MP is modelled rather than reported. Quest damage, habits, healing quests and daily healing no longer change it.

The model is **SAFTE** (Hursh and others, *Aviation, Space and Environmental Medicine* 2004). It carries a sleep reservoir of 2,880 units. Being awake drains it at 0.5 units a minute; sleep refills it faster when the body clock favours sleep and when the debt is larger, up to 4.4 units a minute. The reported score is its effectiveness:

`MP = 100 × reservoir / capacity + clock × (7 + 5 × debt / capacity) − grogginess + caffeine + mood`

- **Clock** is the 24-hour cosine peaking at 18:00 plus the 12-hour harmonic offset by 3 hours.
- **Grogginess** is up to 5 points at waking, decaying over two hours. It is skipped for naps under 25 minutes, following Brooks and Lack (2006), rather than applied to every waking.
- **Caffeine** multiplies what is missing, `MP = 100 − (100 − MP) × g`, with `g = 1 / (1 + 9.86·D·e^(−0.49·e^(−1.63·D)·t))` for a dose `D` in grams and `t` hours since. That is Study A of Ramakrishnan and others (*Journal of Sleep Research* 2014). It has no absorption delay, so a drink lands at once.
- **How you feel** is the part you report. By default very happy is +2, upset is −5 and very upset is −10 across the mood axis, and ±2 at the ends of the tired-to-alert axis. All are interpolated across the nine steps and adjustable under **Mental → Reminders and mood weights**.

What you report on the tired-to-alert axis is also kept as a check on the model: each day under **Mental → History** marks its check-ins as gold dots against the modelled line, and shows the average gap over the last fortnight. The modelled figure used for that comparison leaves out what the check-in itself adds, so the two are independent. A persistent gap means either the model has your sleep wrong, or you have stopped noticing: under a run of short nights, self-reported sleepiness flattens out while performance keeps falling (Choudhary and others, 2016).

Thresholds come from Williamson and Feyer (*Occupational and Environmental Medicine* 2000), who found 17 to 19 hours awake performs like a blood alcohol of 0.05%, and longer like 0.1%. Through the model those land at **80** (Strained) and **70** (Depleted). Below 80, Home shows the recovery card.

Nights with nothing logged are assumed to be your recent average, so missing days flatten the picture. A night reported with **I didn't sleep** is not filled in. The model runs over the last 14 days at five-minute steps.

There are two kinds of check-in. The **morning** one assumes you have just woken up, so it asks when you fell asleep and records the night exactly. **Every other** one asks only how you feel, and can log a nap or a caffeinated drink. Reminders stay at three times a day: set them or turn them off under **Mental → Reminders and mood weights** or **Settings → Check-in reminders**.

**Mental → History** charts MP at noon, sleep by night and mood, and opens modelled MP and caffeine through any day you logged. Check-ins, sleep, naps, caffeine, mood weights and reminder times are all included in backups.

## Siri and Shortcuts

Open the Home menu and choose **Siri & Shortcuts** to see the phrases and open the app’s actions in Shortcuts.

- “Siri, create a new quest in LifeRPG” or “Siri, LifeRPG quest time”
- “Siri, add a habit in LifeRPG”
- “Siri, show my quests in LifeRPG”

For “Siri, new quest” on the signed iPhone build, choose **Save New Quest to Files**, open the exported file in Files and add it to Shortcuts with its original name. The signed template uses Ask for Input followed by the Create Quest action for `com.lifrpg.quest`. It contains no character data.

Give Siri the title when prompted. Siri creates a one-time character quest using the saved quest defaults, due today. Shortcuts can override the date or size. The habit action adds a daily habit under the named trait or **Daily habits**. The summary returns the total and up to five active tasks ordered by deadline. These actions require authentication and use the same local store as the interface.

## Financial health and Wallet

Open **Financial** and tap **Spend** to set your monthly plan: an allowance, optional luxury subscriptions, and a positive buffer worth 50 FP. Available spending equals allowance minus subscriptions. Tap an amount to type it, or use minus and plus. The first month starts with your existing FP.

After that, **Spend** adds a purchase to this month and shows what it leaves before you save. **Spend → Fix this month’s total** replaces the total, for purchases made before setup, refunds or duplicates. Keep subscriptions out of this total. **Late quests** lists what each late quest took this month and which open quests could be next. **Rewards** opens the reward budget. **Stats** holds the monthly plan, cost targets, home stats and Wallet setup.

**History** charts FP and spending by month for a year, and spending by day for 28 days. Tap a day to see its purchases. Deleting one from the current month gives the money back. Finished months are settled and can’t change. Saves from before version 1.8 kept only the month’s total, so their history starts with the update.

Spending above the available amount reduces FP immediately, down to zero. On the first local day of each calendar month, unused allowance restores FP at the same rate, capped at 100, and spending resets. A deficit carries forward through the lower FP score. The app catches up on launch and treats skipped months as having no recorded spending. Editing the plan recalculates the current month. There is no savings balance. Tasks and daily healing no longer change FP, including on older saves.

To automate in-store iPhone payments, open **Shortcuts → Automation → + → Transaction**, select your USD cards and choose **Run Immediately**. In a blank automation, add **LifeRPG → Record Expense**. Set **Amount** to **Shortcut Input**, tap that variable and select **Amount**. Allow authentication if prompted. This action interprets every numeric amount as USD. Check the total after the first tap. Use a single automation per card, add missing expenses manually and correct the total for refunds or duplicates.

The app stores the plan, the time and amount of each purchase, corrections, the names of late quests that took money, and the results of up to 120 finished months locally. It keeps no merchant names or card details. Normal exports omit the monthly plan and this history unless **Include allowance and spending** is enabled. Original save exports include all data. Keep those files private.

## Personal health playtest

Launch the Debug simulator build with both `--demo-screenshot` and `--critical-health` to try a disposable character at 5 mental HP. The home screen recommends the highest daily damage among overdue tasks for that domain, breaking ties by earliest deadline. Tap Later to collapse the card, or tap the critical bar to reopen it.

Choose **+ → Healing quest** to create a one-time healing quest. The 10 min, 30 min, 1 hour, 2 hour, 5 hour and 1 day estimates restore up to 5, 10, 15, 25, 40 and 40 points respectively. They grant no XP and have no late damage. Physical and mental health stay between 5 and 100. On iPhone, version 2 backups store class-independent healing quests in a separate `healingQuests` array.

## Character quests

On Home, use **+ → Character quest** to create a character quest without a class. The filter and **+** stay below the character panel as you scroll. Choose **All tasks**, **Quests**, **Habits**, **Healing** or **Maintenance** from the filter. The two specialty filters include their matching fetch quests. The full creation menu remains available with any filter selected.

Opening a save or importing a backup converts open class quests into character quests and old daily habits into trait habits. Closed records remain in history without new rewards.

The time estimate suggests Common for 10 or 30 minutes, Uncommon for 1 or 2 hours, and Rare for 5 hours or 1 day. Tap a gift to override the suggestion. **Use suggested** restores automatic selection. Damage is off by default. Selecting HP or MP applies the chosen amount at each overdue midnight.

Open **Menu → Quests → Quest log** to filter tasks or review completed quests. The Quests page also contains repeating schedules, quest defaults and the reward table. A schedule creates occurrences 14 days ahead by default. Changing or stopping a schedule preserves existing occurrences. Each completed character quest rolls a reward once and records it in Quest log without granting XP. Set up your reward buckets and wishlist first. The native backup stores these quests under `characterQuests`.

## Home cards and loot boxes

Tap the left icon or swipe right to confirm completion. Swiping right on a blocked task reveals a red stop sign. Finish its requirements or wait for its scheduled day. The symbol at the right of the title shows the loot box tier. A repeat symbol identifies a recurring task. A link on a practice means it counts toward an active training quest. A habit shows how many of today's habits in its trait are done. The final one shows the points it will earn, up to the rank cap. Upcoming dates and overdue damage appear only when relevant.

Healing and maintenance quests use the same loot box table as character quests. The estimated time suggests a tier that can be overridden. A recurring maintenance plan copies these settings to future occurrences. Older maintenance tasks default to 30 minutes, and older healing tasks use their saved size. Completed records receive no retroactive rewards. Practice remains the only source of XP.

## Fetch quests

Turn on **Fetch quest** in a character, maintenance, healing or training quest editor. Enter each required item and its quantity. Practices and habits do not have this option.

On Home or in the quest log, look for the small cart beneath the quest icon. Tap the card to show the checklist. Tap a row to mark the entire quantity collected or clear it, or use the plus and minus controls to adjust individual units. Unchecking an item locks completion again. Finishing the checklist unlocks the original quest's completion action and reward.

Undated fetch quests appear under **Anytime**. They have no overdue damage, maintenance risk or damage deadline. For recurring character and maintenance quests, the date sets when each fresh checklist appears. Asset improvements still apply when you confirm completion.

Training quests remain under **Training**. They require both their session target and their items. If you finish the sessions first, collect the remaining items, open **Review and claim loot box** and tap **Claim quest loot box**. No extra practice is required. If you collect the items first, the last session awards both loot boxes as usual.

Fetch checklists and quantities are saved in iPhone backups. Try the disposable sample with `--demo-screenshot --demo-fetch --demo-training`.

## Character sheet

Tap the portrait or character sheet icon on Home. The sheet lists trait ranks and class levels. Choose **New trait** or **New class** below the corresponding list, including when the list is empty. Tap an existing trait to manage habits or a class to see its **Progress** and **Skills**.

### Class progress

- The blue chart shows cumulative hours of purposeful practice over time. All skills and paused practices in the class count. The chart uses completed sessions, so estimates, habits and legacy XP never add hours.
- Tap **Log measurement** to add a baseline, even before your first practice. Give it a name and unit such as Rapid rating in Elo or Reading speed in WPM. You can also set up measurements or correct their labels in the class editor. Tap **Log** for later readings.
- The gold chart puts each result at the total practice hours logged by its measurement date and time. Adjust the date for past results. Tap the measurement name to switch to a different series or create another one. Tap any history row to correct or delete it. Measurements do not change levels or grant rewards.
- Open **Skills** to add or edit skills, see practice levels and legacy XP, or start a practice with the class preselected.

Native backups store optional measurement histories on each class. Use Debug arguments `--demo-screenshot --demo-progress --screen-classes` to try a disposable chess example with sample ratings.

### Traits

Open a trait on the character sheet to add recurring habits. **Home → + → Habit** also lets you create a trait. Choose weekdays, time estimate and loot box tier. Health restoration is off by default. Select HP, MP or both to set the amount restored per bar, or deselect them all to turn it off. Swipe left on the Home card to edit or cancel a habit.

Each completed habit restores the selected bars and awards a loot box. Completing all scheduled habits for a trait earns 2 points once per day. No skill XP or health damage applies to trait habits. Traits lose 1 point at each local midnight, including days off, down to zero. Rank I starts at 2 points and each further rank takes 10 more, up to Rank X at 92. The first time a trait reaches Rank V or X it awards an additional Epic or Legendary loot box, respectively.

Native backups include trait schedules, most recent completions, rank points and milestone flags in `personalTraits`. Use `--demo-screenshot --demo-traits` for a disposable example.

## Practices and training quests

Start with **Home → + → Practice**. Choose a class, skill, repeat schedule, planned hours and loot box. **+ → Training quest** links a session target to one practice. Sessions logged before the quest starts stay in your lifetime skill total. A practice can have one active training quest. Training quests have no due date.

Practices repeat daily by default. After you log one, its next occurrence becomes available at local midnight or on your next scheduled day. Practices share the quest cards in Today and Upcoming on Home. Tap the practice icon or swipe right to log a session. Swipe left to edit or pause. The collapsible Training section shows only active goals with their remaining session counts.

Choose **Log** and confirm the actual focused hours. Every session counts once regardless of length. Only logged practice earns XP. Skill experience is measured in focused hours using the [progression curve](../progression.md). Completing a quest or habit never adds experience, even when an older backup includes an XP value. Existing levels and previously earned XP are retained.

When practice advances a skill to a new level, the class gains 125 XP times the new skill level. Four skills reaching level 1 fill the initial 500 XP class bar. All practices linked to the same skill share its hours. Completing a training quest can award a second loot box but adds no extra hours or XP. When both loot boxes are earned in the same session, the second roll uses the remaining monetary budget.

**Menu → Quests → Training** lists practices, including those already logged today. Tap one to view session history, edit, pause, resume or start another goal. The native backup stores sessions and goals in `practiceLog`. Use `--demo-screenshot --demo-training` in Debug to try the last session of a disposable example.

## Rewards and finances

Choose **Rewards** in the bottom bar. **Treasure chest** holds your running totals of money and time, plus wishlist items you have won. Use part of a balance, review history, or undo your latest use. The chest tracks everything locally and never moves money.

A loot box first rolls rarity. That tier then rolls an amount of money, which decides what you can win:

- **Money** adds the roll to one of your money buckets.
- **Time** makes a separate time roll and adds it to one of your time buckets.
- **Wishlist** wins one item that the money roll covers, if the roll is no more than double its cost. The item moves from the wishlist to the chest.
- **Treats** give one small thing you added, like a piece of candy. Only rewards that roll Common or Uncommon can be treats. They do not count toward the reward budget.

For the main reward, each possible type has equal odds, then buckets or matching items within it have equal odds.

Every loot box gives one reward this way. It then has two separate chances at a bonus: 10% each for Common, 20% for Uncommon, 35% for Rare, 50% for Epic and 75% for Legendary. Bonuses lean toward small prizes, so any box can include a treat.

| Box | Common bonus | Uncommon bonus | Rare bonus | Epic bonus |
| --- | --- | --- | --- | --- |
| Common | 100% | – | – | – |
| Uncommon | 85% | 15% | – | – |
| Rare | 75% | 20% | 5% | – |
| Epic | 65% | 25% | 10% | – |
| Legendary | 55% | 28% | 14% | 3% |

A Common bonus is a treat 60% of the time, time 25% and money or a wishlist item 15%. An Uncommon bonus is 35%, 35% and 30%. Rare and Epic bonuses split evenly between time and money or a wishlist item. If no treat is available, or money is paused, that bonus becomes time.

Rewards from the same box are drawn in order, so each counts toward the reward budget and daily limits before the next one.

Add treats in **Reward table**. A treat can have a daily limit from 1 to 20. Once loot boxes have given that many in one day, that treat is out of the draw until the next day.

Swipe left on any bucket or wishlist item to remove it, or tap it and choose the remove button. A removed bucket keeps its balance in the chest, and adding the same name again restores it. You can remove every row. A loot box that has nothing else to give then adds time to a removed time bucket.

In **Reward table → Change ranges**, set the minimum and maximum for money and for time. The defaults are $2 to $50 and 10 to 180 minutes. The five tiers are spaced evenly from Common at the minimum to Legendary at the maximum. Each tier rolls on a normal distribution centered on its point, with a standard deviation of one eighth of the range for money. Time is tighter: at least 95% of rolls land within 5 minutes of the tier’s point. Results outside the range are rolled again. The cutoff therefore pulls real averages slightly inward, most noticeably for Common and Legendary.

Add names and costs in **Wishlist**. The list shows which tier is most likely to match each item and flags items that your money rolls rarely or never reach.

Open **Financial → Rewards** to set the monthly dollar target, initially $0. The target times the current month number gives the cumulative calendar-year cap. Changes apply back to January. A money roll or wishlist item must fit in the unused cap and requires at least 74 FP. Otherwise the loot box gives time or a treat. Spending and deleting a completed quest never restore budget. Unspent balances persist through January.

The iPhone backup stores buckets, ranges, wishlist, monthly target and history in `rewardChest`. Updating an older save keeps all balances and history. Its allowances become money buckets. Reward items you added yourself move to the wishlist and need a cost before they can be won, and the original example items are dropped. Saved “15 minutes of gaming” rewards become 15 minutes each in the **Gaming time** bucket. Other treats you already won stay in the chest until you use them. Older app versions cannot open the new save.

## Assets and maintenance

Open **Menu → Assets** to create a house, vehicle or item. An asset can have a photo and an optional parent. Linked assets have independent ratings and maintenance. To delete an asset, open **Edit → Delete asset**, type the saved name exactly, then confirm. Deleting a parent keeps its children as independent assets and removes the parent’s own quests and schedules.

Set the original cost in USD and choose Function and Appearance from 1 to 20. The model divides the adjustable value between Function (80%) and Appearance (20%). The total adjustable range is ±20% of original cost for houses, ±50% for vehicles and ±100% for items. Each attribute uses nine equal steps below 10 and ten above. The modeled value is a game estimate.

Select **Add maintenance quest** on the asset. Enter the dollar impact on the selected attribute. Preventive work accumulates striped risk linearly from the due date to the damage deadline, seven days later by default. Completing early clears the risk. At the deadline, damage applies once, including when reopening the app after time away. Completing late does not repair damage. A repair or upgrade adds value on completion. Neither mode awards XP.

**One-off** creates a quest immediately, even if its due date is far away. **Recurring** uses the start date as the first due date. Choose a repeat interval in days, weeks, months or years. The app adds each quest at the start of the day 14 calendar days before it is due, or on the next refresh if the app was closed. A short interval can put several upcoming occurrences in the log at once. Missed deadlines still count when you reopen the app.

Schedules retain the first due date and an occurrence count so month-end dates recover after short months. Changing or deleting a generated quest affects only that occurrence. Tap a schedule to change future occurrences or stop repeating. Existing quests remain when the schedule stops.

**Show financial details** uses device authentication. Exported JSON contains unmasked amounts and embedded photos. Keep the backup private. Version 2 stores these iPhone features under `assets`, `maintenanceQuests` and `maintenanceSchedules`.

Launch Debug with `--demo-screenshot --demo-assets --screen-assets` to try the sample assets without affecting saved progress.

## Screenshots

The populated screenshots use a disposable sample character.

- [Assets](Screenshots/assets.jpg)
- [Maintenance](Screenshots/maintenance.jpg)
- [Home with domain shortcuts](Screenshots/compact-home.jpg)
- [Home menu](Screenshots/home-menu.jpg)
- [Quests and training](Screenshots/quests-menu.jpg)
- [Collapsed Training](Screenshots/training-collapsed.jpg)
- [Next practice](Screenshots/training-tomorrow.jpg)
- [Character sheet with classes and traits](Screenshots/character-actions.jpg)
- [Trait details](Screenshots/trait-detail.jpg)
- [Create a habit](Screenshots/create-habit.jpg)
- [New character](Screenshots/character-empty.jpg)
- [Progress dashboard](Screenshots/class-progress.jpg)
- [Log measurement](Screenshots/class-measurement.jpg)
- [Skills](Screenshots/class-skills.jpg)
- [Home toolbar](Screenshots/home-toolbar.jpg)
- [Task filters](Screenshots/task-filter.jpg)
- [Add task](Screenshots/add-task.jpg)
- [Empty home](Screenshots/empty-home.jpg)

- [Practice experience](Screenshots/practice-xp.jpg)
