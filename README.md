# Sealkeeper: Forever

**[Available on CurseForge](https://www.curseforge.com/wow/addons/sealkeeper)**

Stop staring at your buff bar. **Sealkeeper: Forever** is a Paladin addon built for chill, low-stress raiding and dungeon runs on **WoW: Forever** — it watches your Seal, Righteous Fury, and Aura for you, and keeps you honest about whether your party is actually getting your Blessing, so you can just play instead of babysitting timers.

![Sealkeeper status window](docs/status-window.png)

## Features

- **Seal / Righteous Fury / Aura alerts** — a popup banner and/or sound the instant one of these drops off, with an optional early warning a few seconds before it expires. Never get caught with a dead Seal mid-pull again.
- **Party Blessing tracking** — tracks whether *your* Blessing specifically (not just "a" Blessing from any paladin) is up on each party member, so you always know who still needs a buff.
- **Movable status window** — a small always-on panel with a dark slate frame: your Seal front and center as the largest icon with a cooldown-style sweep for its re-cast reminder, Righteous Fury to its left and Aura to its right (icons by default, switchable to plain text), each bordered green or red depending on status, plus one row per party member:
  - **Your own Blessing icon on the left** of the name, **another paladin's Blessing icon on the right** — at a glance you can tell if someone's covered, and by whom.
  - Rows turn green when the player has your Blessing, red when they don't, and grey with an **"(offline)"** or **"(out of range)"** label when you can't reach them.
  - **Click a row to cast a Blessing on that member directly** — plain click = Blessing of Kings, Ctrl-click = Might, Shift-click = Wisdom by default, and each one is reassignable in the settings panel. No targeting, no macros to set up yourself, and it never misfires onto your current target or yourself.
  - Drag it anywhere, or right-click for a quick menu: resize, lock the window in place, toggle minimal look, hide it, or jump to the full settings panel.
  - Optional minimal look — hide the title and close button, just the icons and rows:

    ![Sealkeeper status window, minimal look](docs/status-window-minimal.png)
- **Combat-aware tracking (since v1.5)** — casting your Seal, Righteous Fury, Aura, or a Blessing on a party member now marks it as up the instant the cast succeeds, instead of waiting for a buff scan the client blocks for the rest of the fight. Your Seal gets its own 30-second re-cast reminder, and Righteous Fury its real 30-minute one, so even when you can't confirm the exact state mid-combat, you'll still be told to refresh in time.
- **Partial pause in battlegrounds and arenas (since v1.6)** — party Blessing tracking pauses there, since it genuinely needs aura reads on other people that stay hidden the whole match. Your own Seal, Righteous Fury and Aura keep tracking and alerting exactly like in combat, and the window shrinks to fit when there's no party list to show.
- **Fully configurable** — pick from eight built-in alert sounds, set per-alert volume, colors, text size, and messages for every alert, all from an in-game settings panel (slash commands work too, if you prefer those).
- **Alert throttle** — a minimum gap between repeat alerts for the same buff, so a flickering connection doesn't turn one dropped Seal into a sound-spam.
- **Any client language** — buffs are recognised by spell, not just by English name, so alerts and click-to-cast work on German, French, Spanish, Russian, Chinese, Korean and other clients.
- **No false alarms** — dead, offline and out-of-sight party members are skipped, not reported as unbuffed; your own death doesn't set off a wall of alerts; BoP/Freedom/Sacrifice don't count as your Blessing.
- **Class-colored names** — party rows are colored by class so your raid frames and the status window always agree at a glance.

## Installation

1. Download the latest release and unzip it.
2. Copy the `PaladinSealAlert` folder into your `World of Warcraft\_classic_beta_\Interface\AddOns\` directory.
3. Restart the game or reload your UI (`/reload`).

## Getting started

Type `/sealalert options` in-game to open the full settings panel, or `/sealalert` for a list of every slash command. A quick sample:

```
/sealalert sound on|off
/sealalert group on|off
/sealalert scale 1.2
/sealalert blessing ctrl wisdom
/sealalert groupwarn 15
/sealalert options
```

## Known limitations (WoW: Forever beta)

This addon was built and tested during the first weeks of the WoW: Forever beta, which has a few client-side quirks worth knowing about:

- **Buff reads are blocked entirely while you're in combat.** This is a deliberate client restriction (aura data is hidden from addons during combat). Since v1.5, casting your Seal/RF/Aura or a Blessing is picked up immediately regardless, so the status window stays accurate for anything you actively (re)cast mid-fight — but a buff lost some other way (manually cancelled, dispelled, expiring on its own) still only shows up once combat ends. Click-to-cast always worked mid-fight — it doesn't need a fresh aura read.
- **The status window and its click bindings are frozen during combat.** Its click-to-cast rows are protected frames, so rows for people who join mid-fight, binding changes, hiding and resizing all apply automatically as soon as combat ends.
- **"Out of range" detection is best-effort.** Range checks are subject to the same anti-automation restriction as buff reads on this client, so a member who's actually out of range may not always get flagged — offline detection is unaffected and always accurate.
- **Alert sounds are all built-in** (no custom audio files) — `PlaySoundFile` on a real external file is silently broken on this client, so every alert uses the game's own sound library instead, which doesn't hit that bug.

None of these affect the addon's core alerting — they only limit what's possible during combat lockdown.
