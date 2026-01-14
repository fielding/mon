# mon - Orchestration Monitor

A TUI for humans to monitor multi-agent orchestration in real-time. Provides a unified view across `log` events, `box` messages, and `tix` tickets.

## Philosophy

The individual tools (`log`, `box`, `tix`) are designed for agents and scripts - simple CLI interfaces with `--json` output for composition.

`mon` is for humans sitting at a terminal watching agents work. It merges all data sources into a single timeline with rich visual presentation.

## Usage

```bash
mon                                         # Start TUI in current directory
mon /path/to/session                        # Monitor specific session
mon --replay ~/.review-crew/history/...     # Replay historical session
```

## Interface

```
┌─ mon ─────────────────────────────────────────────────────────────────┐
│ [Events] [Messages] [Tasks] [All]                          Filter: _  │
├───────────────────────────────────────────────────────────────────────┤
│ 10:01:15 ░ orchestrator      agents launched                          │
│ 10:02:33 ▶ opus → reviewers  INITIAL_REVIEW: Found 3 potential issues │
│ 10:02:45 ▶ gpt → reviewers   INITIAL_REVIEW: Code looks clean         │
│ 10:02:46 ░ orchestrator      phase transition: review → discussion    │
│ 10:03:12 ▶ orch → reviewers  DISCUSSION_READY                         │
│ 10:03:45 ▶ opus → reviewers  CHALLENGE: @gpt did you check auth.ts?   │
│ 10:04:01 ▶ gpt → reviewers   VERIFIED: Good catch, missed that        │
│ 10:04:30 ⚠ monitor           agent stuck: gemini idle 120s            │
│ 10:05:00 ░ orchestrator      sending nudge to gemini                  │
│ 10:05:15 ▶ gemini → reviewers INITIAL_REVIEW: Sorry, found 1 issue    │
│ 10:06:00 ▶ orch → reviewers  CALL_FOR_VERDICTS                        │
│ 10:06:30 ▶ opus → orch       VERDICT:MERGE                            │
│ 10:06:45 ▶ gpt → orch        VERDICT:MERGE                            │
│ 10:07:00 ▶ gemini → orch     VERDICT:MERGE                            │
│ 10:07:01 ░ orchestrator      consensus reached: MERGE (3/3)           │
├───────────────────────────────────────────────────────────────────────┤
│ Tasks: 0 todo, 0 doing, 0 done                    Events: 47  Msgs: 12│
└───────────────────────────────────────────────────────────────────────┘
```

## Views

### Timeline (default)
Merged chronological view of all events and messages. Color-coded by source type:
- `░` Log events (dim)
- `▶` Box messages (bright)
- `◆` Tix updates (accent)
- `⚠` Warnings (yellow)
- `✖` Errors (red)

### Messages
Box messages only, threaded view. Shows conversation flow between agents.

### Events
Log events only. System-level observability.

### Tasks
Tix tickets with status. Shows what work is tracked.

## Keybindings

```
Tab         Cycle views (All → Events → Messages → Tasks)
/           Filter prompt
j/k         Scroll down/up
g/G         Jump to top/bottom
f           Follow mode (auto-scroll to new items)
Enter       Expand selected item (show full body/data)
q           Quit
?           Help
```

## Filtering

```
/opus                   # Show items mentioning "opus"
/source:orchestrator    # Log events from orchestrator
/to:reviewers           # Box messages to reviewers
/level:warn             # Warnings and errors only
/since:5m               # Last 5 minutes
```

## Features

### Live Updates
Watches all stores for changes and updates the display in real-time. Uses file watching (kqueue/inotify) rather than polling.

### Replay Mode
Load a historical session and step through it:
```bash
mon --replay ~/.review-crew/history/owner/repo/123/2024-01-15_10-00-00
```

Replay controls:
- `Space` - Play/pause
- `←/→` - Step backward/forward
- `1-9` - Playback speed

### Export
```
:export timeline.json    # Export current view as JSON
:export timeline.md      # Export as markdown
```

## Configuration

`~/.config/mon/config.toml`:
```toml
[theme]
events = "dim"
messages = "bright"
warnings = "yellow"
errors = "red"

[behavior]
follow = true           # Auto-follow by default
max_lines = 1000        # Keep last N items in memory

[sources]
log = true
box = true
tix = true
```

## Store Discovery

`mon` looks for stores in this order:
1. Explicit path argument
2. Walk up from cwd looking for `.log/`, `.box/`, `.tix/`
3. Environment variables: `LOG_STORE`, `BOX_STORE`, `TIX_STORE`

Works with any combination of stores present - shows what's available.

## Building

```bash
cd ~/src/hack/mon
zig build -Doptimize=ReleaseFast
```

## Dependencies

Uses Zig's standard library for terminal handling. No external TUI framework - keeps it simple and fast.

## Design Notes

### Why a Separate Tool?

The individual tools (`log list`, `box list`, `tix list`) are optimized for scripting and agent use. Adding TUI capabilities to each would bloat them.

`mon` is purely for human consumption - it can take liberties with presentation that wouldn't make sense in a CLI tool (colors, live updates, interactive filtering).

### Why Not a Web UI?

Terminal-native means:
- Zero setup (no server, no browser)
- Works over SSH
- Fits the Unix workflow
- Fast startup

A web UI could exist later for team dashboards, but `mon` is for the developer at their terminal.

## Part of sprawl

`mon` is part of [sprawl](https://github.com/fielding/sprawl), a collection of composable tools for multi-agent orchestration.

| Tool | Description |
|------|-------------|
| [tix](https://github.com/fielding/tix) | Lightweight issue tracker |
| [box](https://github.com/fielding/box) | Mailbox messaging for agent-to-agent communication |
| [vent](https://github.com/fielding/vent) | Event logging for observability |
| [hold](https://github.com/fielding/hold) | Block until a condition is met |

## License

MIT
