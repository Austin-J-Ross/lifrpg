# LifeRPG character and quest design

You are the **Character**. Your character sheet brings together your health, expertise, habits, possessions, and accomplishments. This document records the intended design. The apps may still use earlier rules.

## Character hierarchy

- **Vitals** show how you're doing physically (HP), mentally (MP), and financially (FP).
- **Character Quests** cover one-time personal responsibilities.
- **Classes** represent areas of expertise. A skill can belong directly to a class or to one of its subclasses.
  - **Skills** represent what you can do. Each skill can have recurring **Practices** and **Training Quests** that count completed practice sessions.
- **Traits** represent who you're becoming. Recurring **Habits** build and maintain trait ranks.
- **Assets** represent what you own and maintain. Each asset has its own stats, condition, and **Maintenance Quests**.
- **Achievements** record what you've accomplished.
- **Status effects** describe temporary conditions.

## Creation menu

| Type | Belongs to | Example | What it affects |
| --- | --- | --- | --- |
| Character Quest | Character | Schedule a doctor's appointment | Vitals, achievements, or status effects |
| Training Quest | Skill | Complete 20 alternate-picking sessions | Practice milestone and present |
| Maintenance Quest | Asset | Change the oil in your car | Asset stats and condition |
| Habit | Trait | Make your bed every morning | Health recovery and trait rank |
| Practice | Skill | Practice alternate picking for 0.5 hours | Purposeful practice time and progress toward a Training Quest |

A Practice records a duration in fractional hours. A Training Quest sets a target number of completed sessions. For example, 20 half-hour sessions count as 20 repetitions and 10 hours of purposeful practice. See [progression design](progression.md) for skill and class progression.

## Trait ranks

Habits recur until canceled. Health restoration is optional and off by default. A habit can restore one or more selected bars. Missing a habit causes no direct health damage. Habits do not award skill XP.

Each trait loses 1 point at the start of each day, down to a minimum of 0. Completing all of that day's scheduled habits for the trait earns 2 points total, regardless of the number of habits. Points cap at 92.

| Rank | I | II | III | IV | V | VI | VII | VIII | IX | X |
| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| Total points | 2 | 12 | 22 | 32 | 42 | 52 | 62 | 72 | 82 | 92 |

The first successful day earns Rank I. With daily habits and perfect consistency, Rank X arrives on day 91.

## Presents and trait milestones

Every completed task earns one present. Practice alone directly earns skill XP. The estimated time is a slider from 10 minutes to 1 day. It suggests Common up to 45 minutes, Uncommon from 1 to 2 hours, and Rare from 3 hours.

A late quest never costs HP or MP. A quest can carry financial damage instead: an amount in dollars that comes out of the monthly allowance at the first midnight after the due date, or at every midnight until it is finished. Finishing the quest gives nothing back. Without an allowance nothing is taken.

Estimated time is separate from actual practice time.

Each trait awards **one Epic present the first time it reaches Rank V** (42 points) and **one Legendary present the first time it reaches Rank X** (92 points). These are additional to the task reward. Keep a permanent record of the awarded milestones on that trait across saves and restores. Decay and regaining a rank never repeat an award.

| Present | Common | Uncommon | Rare | Epic | Legendary |
| --- | ---: | ---: | ---: | ---: | ---: |
| Common | 94.98% | 5% | 0% | 0.01% | 0.01% |
| Uncommon | 39% | 59.98% | 1% | 0.01% | 0.01% |
| Rare | 0% | 39% | 59.99% | 1% | 0.01% |
| Epic | 0% | 0% | 35% | 60% | 5% |
| Legendary | 0% | 0% | 5% | 35% | 60% |

Players can choose the present tier only. The app randomly selects Ribbon Burst, Starfall, or Phoenix for each reveal, avoiding immediate repeats. Animation choice has no effect on reward odds. Surprise is an effect, not a selectable tier.

The present tier determines the odds. The reveal celebrates the rarity actually rolled. A surprise Legendary from an ordinary present gets a special animation.

## Open questions

- Should Character Quest completion rewards and overdue penalties be independently configurable? Should either be required?
- How should trait points work on days when no habits are scheduled?
- Which stats should different assets have, and how should Maintenance Quests affect them?
