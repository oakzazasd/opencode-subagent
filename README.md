# OpenCode Orchestrator Subagent Setup

A portable **OpenCode 2.x** setup that turns the built-in `build` agent into a lead orchestrator with a small team of subagents.

## What you get

| Agent | Role | Access |
|---|---|---|
| `advisor` | Planning, tradeoffs, architecture decisions | read-only (no edit, no shell) |
| `code-review` | Bug hunting and review, reports findings | read-only (no edit) |
| `researcher` | Docs, API facts, codebase questions | read-only (no edit) |
| `worker` | Implements one slice of work | read/write, 60 steps |

Plus an **orchestrator plugin** that makes `build` behave like a lead: it plans the work, consults `advisor` when the plan involves a real choice or risk, splits work into slices, launches `worker`s in parallel, and uses `code-review` / `researcher` when useful. For visual work it also passes relevant image paths to `advisor` and `code-review` so they can actually see the screenshots/renders. The plugin is **toggleable**.

## Why a plugin instead of a custom agent

In OpenCode 2.x, a custom agent's Markdown `system` body **replaces** the built-in base prompt (the harness rules and the dynamically-generated tool guidance). If you build the orchestrator as a custom agent, you lose those.

The plugin hooks `ctx.session.hook("context", ...)` and appends the orchestration instructions to the `build` agent at request time. Result:

- `build` keeps its real, version-matched base prompt **and** live tool guidance.
- Orchestrator behavior is added on top.
- Flip it off and you have plain `build` again.

## Repository layout

```text
agents/
  advisor.md
  code-review.md
  researcher.md
  worker.md
custom-plugins/
  orchestrator/
    index.ts
opencode.example.json
install.sh
```

## Requirements

- **OpenCode 2.x** (the plugin uses the V2 plugin API; it will not work on V1).
- Model providers. `advisor` and `researcher` use `agy-agent/gemini-4-neon#high` and `agy-agent/gemini-helium#high` from the [`opencode-agy-agent`](https://github.com/NeuralNomadsAI/opencode-agy-agent) plugin (Google Antigravity via `agy acp`, Gemini models); `code-review` uses `OptopusAPI/gpt-6.2-sol#high`. If you use different providers, edit the `model:` lines in `agents/*.md` (or delete them so the agent inherits the session model).

## Install

### 1. Install OpenCode and configure your provider

Install OpenCode 2.x and make sure a provider/model works. Then either use your existing `~/.config/opencode/opencode.json` or start from `opencode.example.json`.

### 2. Copy the agents and plugin

Clone this repo and run the installer:

```bash
git clone https://github.com/oakzazasd/opencode-subagent.git
cd opencode-subagent
./install.sh
```

`install.sh` copies:

- `agents/*.md` → `~/.config/opencode/agents/`
- `custom-plugins/orchestrator/index.ts` → `~/.config/opencode/custom-plugins/orchestrator/index.ts`

It then adds `default_agent` and the `plugins` entry to `~/.config/opencode/opencode.json` if missing (backing up the file first). It **does not** touch your provider/API key.

<details>
<summary>Manual install (no script)</summary>

```bash
CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
mkdir -p "$CONFIG/agents" "$CONFIG/custom-plugins/orchestrator"
cp agents/*.md "$CONFIG/agents/"
cp custom-plugins/orchestrator/index.ts "$CONFIG/custom-plugins/orchestrator/index.ts"
```

Then add these top-level keys to `~/.config/opencode/opencode.json`:

```jsonc
{
  "default_agent": "build",
  "plugins": [
    {
      "package": "./custom-plugins/orchestrator",
      "options": { "enabled": true }
    }
  ]
}
```

The `package` path is relative to the config file (`~/.config/opencode/`).

</details>

### 3. Reload

```bash
opencode reload
```

### 4. Verify

```bash
opencode debug agents
```

You should see `advisor`, `code-review`, `researcher`, `worker` (mode `subagent`), and `build` (mode `primary`).

Then, in a `build` session, ask something that needs a team, or run a quick check:

> Use the advisor subagent to recommend single-file HTML vs React for a throwaway dashboard, then answer in one line.

If the plugin is active, `build` will delegate. If it is off, it will answer directly.

## Toggle orchestrator mode on/off

Edit `~/.config/opencode/opencode.json`:

```jsonc
"options": { "enabled": true }   // true = orchestrator, false = plain build
```

Config changes are watched and reload automatically — no restart needed.

You can also force-disable without editing config:

```bash
OPENCODE_ORCHESTRATOR=0 opencode
```

(The env var is read at plugin setup, so it applies to that process.)

## Customize

- **Models:** edit `model:` in `agents/*.md`. Remove the line to inherit the session model.
- **Worker budget:** `steps: 60` in `agents/worker.md`. Raise it for bigger slices, or keep it and split work smaller.
- **Which agent gets orchestrator mode:** in `custom-plugins/orchestrator/index.ts`, change `event.agent !== "build"` to your primary agent ID.
- **Instructions:** edit `TEAM_PROMPT` in the same file. Keep the "consult `advisor` if it would help" rule (Step 2) for advisor to actually get called, the "Sharing visual context" section so visual work gets checked with real images, and the "delegate at least one slice" rule for the intended behavior.

## Visual context

Subagents start with fresh context and OpenCode's `subagent` tool only takes a text prompt — there is no image attachment field. Instead, the orchestrator prompt tells the lead to include relevant **absolute image paths** in the prompt to `advisor` or `code-review` (with a note on what each image shows and what to check), and those agents open the images with the `read` tool. This is only requested when visuals actually matter to the decision or review (UI/layout, 3D renders, image assets, charts, visual bugs), not on every call.

## Windows

OpenCode reads config from `%USERPROFILE%\.config\opencode\`. Either run `install.sh` from Git Bash/WSL, or copy the folders manually and add the JSON keys with your favorite editor.

## Troubleshooting

**Plugin not applying.**
Check the server log for a load line:

```bash
grep -i "loading plugin" ~/.local/share/opencode/log/opencode.log | tail
```

You should see your `custom-plugins/orchestrator/index.ts`. Note that `opencode plugin list` only lists package-installed plugins; local plugins can be absent there while still loaded.

**Agents not found.**
Confirm the files are in `~/.config/opencode/agents/` and run `opencode reload`, then `opencode debug agents`.

**Model errors.**
Your provider must expose the exact model IDs in each agent's `model:` line. Otherwise remove `model:` to inherit, or change the IDs.

**Plugin works for build only.**
That is intentional. Subagent sessions (`worker`, `advisor`, ...) do not receive the orchestrator block.

## Quick self-test

Run this to confirm the plugin and agents:

```bash
opencode run --agent build --archived \
  "Do not call tools. Answer exactly 2 lines. Line1: YES or NO - does your system prompt contain 'Orchestrator mode (enabled)'? Line2: YES or NO - does it contain 'coding agent harness'?"
```

Expected with the plugin enabled: `YES` then `YES`.

With `"enabled": false`: `NO` then `YES`.

To verify the plan-then-advise rule, run a small task with a real design choice, without mentioning any agent name:

```bash
opencode run --agent build --archived \
  "Build a tiny task queue: src/queue.js plus cli.js. Choose a simple persistence format, compare at least two options, and justify the pick in a README."
```

With the plugin enabled, the build session should draft a plan and then launch the `advisor` subagent before delegating to `worker`s or editing.
