# C2 preferences

## Command

```bash
c2 preferences [show]
c2 preferences get KEY
c2 preferences set KEY VALUE
```

Aliases: `c2 prefs`, `c2 preference`.

**`c2 preferences`** shows and changes your **global** C2 preferences — settings
that apply to every repository on this machine. They are stored in the settings
file C2 already reads, `${XDG_CONFIG_HOME:-$HOME/.config}/c2/config` (parsed,
never executed).

This is a separate store from the other two configuration commands:

| Command | Store | Scope |
|---------|-------|-------|
| `c2 preferences` | `$XDG_CONFIG_HOME/c2/config` | Global C2 behavior (this machine) |
| [`c2 config`](config.md) | `.c2/config` | One repository's C2 project profile |
| [`c2 git-config`](git-config.md) | Git's own config | Git settings (`user.name`, …) |

## Preferences

| Key | Values | Meaning |
|-----|--------|---------|
| `interaction.mode` | `auto` (default) | Guide only when a terminal is present and a choice is actually needed |
| | `interactive` | Proactively offer menus and prompts |
| | `direct` | Never open menus or prompts; require explicit flags/arguments |

## Per-run override

A per-command flag overrides the stored preference for a single run **without
changing it**:

| Flag | Effect for that run |
|------|---------------------|
| `--interactive` | Force interactive behavior |
| `--direct` (alias `--no-interactive`) | Force non-interactive behavior |

These are **separate from `--yes`**: `--yes` only answers confirmations, it does
not change interaction style. The interaction mode controls *style* only — it
never grants permission for a dangerous action. Destructive and force operations
still require their confirmation (or `--yes`), so `--direct` alone never
auto-approves them.

Precedence (later wins): built-in default → the stored `interaction.mode` → the
per-run flag.

## Exit codes

| Code | When |
|------|------|
| 0 | Shown, read, or set (including a `--dry-run` set, which writes nothing) |
| 2 | Bad arguments, or an unknown preference key |
| 4 | An invalid value for a known preference |

## Examples

```bash
c2 preferences                               # show current preferences
c2 preferences get interaction.mode
c2 preferences set interaction.mode direct
c2 --dry-run preferences set interaction.mode interactive
c2 --direct status                           # one run, no prompts; stored value unchanged
```

## Tests

`tests/preferences/test_preferences.sh` (show/get/set, persistence across runs,
invalid value rejected, `--dry-run` writes nothing, other settings lines
preserved, and the override flag kept separate from the stored value) and
`tests/core/test_interaction.sh` (the resolver policy matrix).
