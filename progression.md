# LifeRPG progression design

The agreed curve runs from **20 hours of purposeful practice at level 1** to **20,000 hours at level 20**. The cap represents an exceptional lifetime achievement. Players can make meaningful progress without ever reaching it.

This document records design decisions. The apps may still use earlier rules.

## Level thresholds

Use cumulative hours to find the highest level reached. A new skill starts at level 0. The last column shows the work required to advance from the previous level.

| Level | Total purposeful practice (hours) | Hours since previous level |
| ---: | ---: | ---: |
| 0 | 0 | — |
| 1 | 20 | 20 |
| 2 | 80 | 60 |
| 3 | 140 | 60 |
| 4 | 210 | 70 |
| 5 | 300 | 90 |
| 6 | 420 | 120 |
| 7 | 580 | 160 |
| 8 | 800 | 220 |
| 9 | 1,100 | 300 |
| 10 | 1,500 | 400 |
| 11 | 2,000 | 500 |
| 12 | 2,650 | 650 |
| 13 | 3,500 | 850 |
| 14 | 4,600 | 1,100 |
| 15 | 6,000 | 1,400 |
| 16 | 7,700 | 1,700 |
| 17 | 9,800 | 2,100 |
| 18 | 12,500 | 2,700 |
| 19 | 15,800 | 3,300 |
| 20 | 20,000 | 4,200 |

For example, at 400 hours a player is level 5, with 20 hours remaining until level 6. They have completed 100 of the 120 hours in the current level.

## What counts as practice

Purposeful practice means focused work toward a specific improvement, with feedback that guides the next attempt. It can be self-directed or coached. For example, practicing a picking pattern with a metronome and correcting timing errors counts. Buying guitar strings can complete a quest without earning picking practice hours.

## Classes, subclasses, and skills

Users decide how to organize their skills. Premade classes can serve as editable starting points. A skill can belong directly to a main class or to a subclass.

```text
Musician (main class)
├── Reading sheet music (skill)
└── Guitarist (subclass)
    └── Picking (skill)
```

- Classes derive experience from skills. Higher-level skills contribute more XP.
- Four level 1 skills directly under a class should bring that class to level 2. Together they represent 80 hours of purposeful practice.
- **Provisional rule** — A subclass contributes 30% of its earned XP to its parent. For example, 100 Guitarist XP would contribute 30 Musician XP. The player logs the practice once.
- The exact skill-to-class XP calculation remains open. Keep actual practice hours separate from inherited XP so the same session is counted only once in lifetime totals.

## Why this curve

The shorter early intervals recognize substantial progress within the first few hundred hours. Later intervals grow as the player approaches a rare lifetime milestone. The thresholds are game design choices. Practice time alone cannot establish a person's proficiency.

Two chess studies informed the discussion. They measured different activities, so their hours should be interpreted separately.

- [Charness et al. (2005), Figure 1](https://clinica.ispa.pt/sites/default/files/11_-_the_role_of_dp_in_chess_expertise.pdf#page=11) compared serious solo study across rating groups during the first decade of serious chess play.
- [Gobet and Campitelli (2007), Figure 1](https://gambit.se/chess-research/bearbetat-material/gobet-campitelli_2007_domain-specific-practice-handedness-starting-age-chess.pdf#page=45) found considerable variation in national ratings among players with similar study hours. Their separate analysis of time to a 2,200 rating included group practice and tournament play.

## Open design questions

1. Which rank names recognize early accomplishments and stay motivating during long intervals between levels?
2. Should demonstrated ability affect titles or appear as a separate measure, such as a chess rating?
3. How should skill progress translate into class XP? Should credit accrue continuously, at milestones, or both? How should breadth and specialization compare?
4. Does the provisional 30% contribution work for users who practice primarily through subclasses?
5. Which intermediate rewards should appear before level 1 and between later levels?
6. How should users enter experience acquired before joining LifeRPG?
