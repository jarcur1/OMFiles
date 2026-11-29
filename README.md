# OMFiles (`omp-omfiles`)

Native [Oh My Pi (OMP)](https://github.com/can1357/oh-my-pi) plugin providing selectable multi-agent workflows (**Normal**, **Deep**, **Cyber**, and **Code**) and seven specialized agents.

Workflows guide the top-level manager's coordination, reasoning, and delegation patterns. They operate within OMP's native plugin architecture and respect host permissions and user approval settings.

## What is included

| Component | Path | Description |
| --- | --- | --- |
| Extension Entry | `src/index.js` | Registers `/workflow` commands and manages session workflow prompts and state. |
| Shared Policies | `rules/omfiles.md` | Static, always-applied multi-agent routing rules and tool/subagent safety policies (`alwaysApply: true`). |
| Workflows | `workflows/*.md` | Active workflow instructions for `normal`, `deep`, `cyber`, and `code`. |
| Specialist Agents | `agents/*.md` | Seven specialized agents with dedicated role definitions and restricted toolsets. |
| Antigravity Wrapper | `bin/agy-run.sh` | Rate-limited wrapper through which `code-scout` and `code-builder` call the official `agy` CLI. |
| Config Examples | `config.example.yml`, `models.example.yml`, `agy-settings.example.json` | Optional reference templates for manager roles, approvals, custom providers, and the `agy` command allow-list. |

## Installation

You can install `omp-omfiles` directly from GitHub into your OMP environment.

### Isolated Profile (Recommended)

Using a dedicated profile keeps plugin settings, authentication, and sessions separate from your default profile:

```sh
omp --profile omfiles plugin install github:jarcur1/OMFiles
```

### Default Profile

To install into your default profile:

```sh
omp plugin install github:jarcur1/OMFiles
```

Restart OMP after installation to ensure all plugin extensions, rules, and agents are discovered.

Start the profile you installed into:

```sh
omp --profile omfiles
```

Use `/login` to authenticate your own supported providers and `/model` to inspect available models. Installing this plugin does not supply subscriptions, API keys, or access to the specialists' default models.

## Workflow Commands and Switching

Workflow selection is explicit and managed via the `/workflow` command. Workflow mode is independent of the manager model, allowing you to switch workflows while keeping your preferred model or to change both together.

### Status and Inspection

```text
/workflow
/workflow status
```

Reports the active workflow mode, current manager model, available modes (`normal`, `deep`, `cyber`, `code`), and command usage. This inspection command does not invoke model inference.

### Switching Workflows

```text
/workflow normal
/workflow deep
/workflow cyber
/workflow code
```

Switches the active workflow instructions for the current session while **keeping your current manager model**. Fresh sessions default to `normal`.

Switches wait for the current work to become idle. If another workflow transition is already pending, the new request is rejected with a retry notification. Navigating to another session or branch while a switch is waiting cancels that pending switch. Navigation is briefly refused while an explicit manager model change is in flight; retry it after the change completes. Workflow selection is available only in the main manager session, not specialist sessions.

### Switching Workflow and Model

```text
/workflow code --model @CODE
/workflow deep --model openai-codex/gpt-6.1-sol
```

Switches the workflow mode and simultaneously switches the manager model using OMP's model resolution.
- Accepts concrete model selectors (e.g., `anthropic/claude-opus-5-5`) or user-configured role aliases (e.g., `@CODE`, `@DEEP`).
- If the selector cannot be resolved or the model change is refused by the host, the workflow mode remains unchanged and an error notification is emitted.

`--model` selects the model; use OMP's native thinking controls for reasoning effort. Selecting a workflow without `--model` never changes your model or thinking settings.

### Session Persistence

- Workflow mode is persisted per session branch under the record namespace `io.github.jarcur1.omfiles.workflow`.
- Only the workflow mode is stored. The plugin does not persist model selectors, respecting OMP's native session model restoration and manual `/model` selections.
- When switching sessions, branching, or navigating session trees, the latest valid mode for that branch is restored (defaulting to `normal` if no mode record exists on the branch).

## Specialist Agents

The plugin provides seven named specialist agents discovered automatically by OMP. The suggested managers are OpenAI GPT-6.2 Sol for Normal, Deep and Cyber, and Anthropic Claude Opus 5.5 for Code (see `config.example.yml`).

| Agent | Default Model Selector | Responsibility |
| --- | --- | --- |
| `code-scout` | `anthropic/claude-haiku-5-5` (low), with Gemini 4 Hydrogen Low through `agy` | Repository exploration and execution-path investigation. |
| `code-builder` | `openai-codex/gpt-6.1-terra` (medium), with Gemini 4 Neon High through `agy` | Routine and moderately complex implementation, tests, build and lint fixes. |
| `code-reviewer` | `openai-codex/gpt-6.2-sol` | Independent primary code review. |
| `claude-critic` | `anthropic/claude-opus-5-5` | Cross-vendor second opinion, teaching, and secondary review. |
| `astra-expert` | `openai-codex/gpt-6.2-astra` | Rare escalation: architecture, system design, hard bugs, adjudication. |
| `cyber-blue` | `openai-codex/gpt-daybreak-blue-latest` | Defensive security analysis, threat hunting, and hardening. |
| `cyber-red` | `abliteration/abliterated-model-large-v2` | Authorized offensive-security and red-team analysis. |

`code-scout` and `code-builder` are controllers: a cheaper OMP model plans the work, hands the heavy lifting to Gemini through the official `agy` CLI, then checks the result itself. See [Antigravity engine](#antigravity-engine-optional) for setup.

### Permissions and Safety Boundaries

- **Tool restrictions:** `code-builder` is the only specialist authorized to mutate files or execute development commands. `code-scout` may run only the `agy-run.sh scout` wrapper. `cyber-red` may write only `.md` files the user explicitly asks for. All other specialists (`code-reviewer`, `claude-critic`, `astra-expert`, `cyber-blue`) are strictly read-only.
- **Destructive commands:** only the top-level manager runs `git push`, `git reset --hard`, `git clean`, `rm -rf` or similar. Specialists never do.
- **Git delivery:** The top-level manager coordinates commits, pushes, and pull requests subject to explicit user direction. Specialists never independently commit or push.
- **Cybersecurity authorization:** Cyber workflows cover authorized defensive and red-team exercises. Scope boundaries provided by the user are strictly observed.
- **Agent Hub:** Press `Alt+A` to inspect running specialist sessions or conduct direct follow-up (such as direct communication with `cyber-red`).

## Antigravity Engine (Optional)

`code-scout` and `code-builder` call Google's official Antigravity CLI (`agy`) through `bin/agy-run.sh`. OMP itself never signs in to Google.

> **Account risk:** Google's consumer Antigravity terms and FAQ reportedly treat wrapping `agy` inside third-party coding agents as unsupported, and users have reported suspensions for it. Read Google's current terms before using this engine on a Google AI Pro or Ultra account. Without `agy`, both agents treat the wrapper call as a failed run: `code-scout` continues with its own read-only tools, and `code-builder` makes small changes itself or reports back to the manager.

To set it up:

1. Install the `agy` CLI and sign in once interactively.
2. Copy `bin/agy-run.sh` to `~/.omp/agent/bin/agy-run.sh`. The agent definitions call it at that path.
3. Merge `agy-settings.example.json` into `~/.gemini/antigravity-cli/settings.json`. Its allow-list lets the engine run read-only commands and standard build, lint and test commands (npm, npx, pytest, cargo) without prompts. In headless mode, a command outside this list ends the run with an empty answer. Set `trustedWorkspaces` to the folder that holds your projects.

The wrapper:

- fixes each role's model and mode: `scout` uses Gemini 4 Hydrogen Low in read-only plan mode; `builder` uses Gemini 4 Neon High in accept-edits mode;
- runs at most 3 engine runs at once, leaves 10 seconds between starts, and allows 60 runs per hour (override with `AGY_MAX_CONCURRENT`, `AGY_MIN_GAP_S` and `AGY_MAX_PER_HOUR`);
- pauses all runs for 15 minutes after a rate limit that outlasts `agy`'s own retries, and stops all runs if `agy` reports a possible account problem, until you delete the `STOP` file it names;
- keeps its state in `~/.omp/agy-rate/`, and ends its output with an `agy usage: ...` line of token counts;
- if the `omp-tokenmunchers` plugin is installed, logs each run's token counts for it.

## Optional Configuration and Providers

Installing the plugin does not alter your existing `config.yml` or `models.yml`. Example configuration files are provided for optional user opt-in:

### `config.example.yml`

Demonstrates role aliases and recommended settings:
- Configuring `modelRoles` (`default`, `DEEP`, `CYBER`, `CODE`) enables role-backed switching such as `/workflow code --model @CODE`.
- Sets `smol` to Claude Haiku, so OMP's built-in agents and small background jobs stay cheap.
- Disables OMP's Google providers, since Gemini is reached only through `agy`.
- Demonstrates safe approval defaults (`tools.approvalMode: always-ask`, `tools.approval.computer: prompt`). Users may explicitly opt into `tools.approvalMode: yolo` for routine operations if desired.
- Configures agent session idle TTL (`task.agentIdleTtlMs: 1200000`).

To use these settings, merge the desired keys into your profile's `config.yml`.

### `models.example.yml`

Provides an optional custom OpenAI-compatible provider definition for `cyber-red` (Abliteration):
- Expects the API key in the `ABLITERATION_API_KEY` environment variable. Never commit secret credentials.
- Merge into your profile's `models.yml` if you have access to this endpoint, or override the specialist's model in your own configuration instead of editing the installed package.

Specialist defaults are independent of the manager model. To substitute models persistently, use OMP's `task.agentModelOverrides` in your own `config.yml`, with concrete selectors or roles you configured. For example, to route `cyber-red` through your `CYBER` role:

```yaml
task:
  agentModelOverrides:
    cyber-red: "@CYBER"
```

This avoids losing substitutions when the plugin is upgraded. Model resolution does not guarantee that your account can make a successful provider request.

## Updating and Uninstalling

### Upgrading

To update the installed plugin to the latest revision of its recorded Git ref:

```sh
# For isolated profile
omp --profile omfiles plugin upgrade omp-omfiles

# For default profile
omp plugin upgrade omp-omfiles
```

### Uninstalling

To remove the plugin:

```sh
# For isolated profile
omp --profile omfiles plugin uninstall omp-omfiles

# For default profile
omp plugin uninstall omp-omfiles
```

Restart OMP after upgrading or uninstalling so the session's rules and agent roster match the installed plugin set. Uninstalling the plugin does not remove your own configuration, credentials, or saved session history.

## Migrating from Manual Configuration Packs

If you previously installed OMFiles by manually copying `RULES.md` and `agents/*.md` into `~/.omp/agent/` or a profile directory:

1. **Back up personal settings:** Back up your existing `config.yml`, `models.yml`, and any custom agents.
2. **Retire obsolete manual rules:** If the installed `RULES.md` contains only the old OMFiles pack, move it to your backup outside OMP's discovery directories. If it contains personal rules too, remove only the old OMFiles sections and preserve the rest. Shared plugin policies now load from `rules/omfiles.md`.
3. **Resolve shadowed agents:** Back up and retire only the previously copied OMFiles agent files you want replaced. Keep personal changes by merging them into intentional user overrides. OMP project/user/profile agents take precedence over plugin-provided agents.
4. **Role inference retired:** Workflows are no longer inferred from model roles. Use the `/workflow` slash command to select workflows.

## Development and Testing

To develop or test `omp-omfiles` locally:

1. Clone the repository:
   ```sh
   git clone https://github.com/jarcur1/OMFiles.git
   cd OMFiles
   ```
2. Link the plugin into your development profile:
   ```sh
   omp --profile omfiles-dev plugin link .
   ```
   > **Note:** `omp plugin link` links the current directory into the active OMP profile. Use a dedicated profile (`--profile <name>`) to avoid altering your daily workflow profile.

3. Run the automated test suite using Node's built-in test runner:
   ```sh
   npm test
   # or directly:
   node --test
   ```

## Verification

### Current agents and rules (November 2026)

The agents, rules and wrapper are the author's live setup, used daily with OMP `19.2.1` on Windows. For this update:

- `node --test`: 25 passing tests; the plugin code is unchanged.
- `npm pack --dry-run` ships the 20 intended files, including `bin/agy-run.sh` and `agy-settings.example.json`.
- The wrapper's scout and builder roles, the `cargo` allow-list entries and its usage line were tested against the real `agy` CLI.

The plugin's install-and-switch checks below were last run on the earlier agent set.

### Plugin (original release)

Verified on Windows with OMP `18.18.2` and Node `24.15.0`:

- `node --test`: 25 passing regression tests, including navigation races, model refusals, empty selectors, specialist isolation, and preservation of existing prompt content.
- A real isolated OMP profile loaded the native plugin, all of that release's agents, shared policies, and `/workflow`.
- All four modes produced exactly one active workflow section in actual provider requests. Workflow-only switches preserved the selected model and reasoning settings.
- Explicit role-backed model selection, invalid-model handling, tree navigation, new-session reset, session switching, and process resume were exercised.
- Existing configuration and approval settings were unchanged.
- `npm pack --dry-run --json` included that release's intended public runtime/documentation files. The package allowlist names shipped files explicitly instead of including private local overrides.

Provider-request checks used ten requests to a temporary loopback-only fixture, not external model services. They verify OMP integration and prompt delivery, not the reasoning quality or account availability of the named cloud models. The temporary profiles and fixture were removed after verification.

## License

[MIT](LICENSE)
