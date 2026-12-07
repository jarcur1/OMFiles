# OMFiles (`omp-omfiles`)

Native [Oh My Pi (OMP)](https://github.com/can1357/oh-my-pi) plugin providing selectable multi-agent workflows (**Normal**, **Deep**, **Cyber**, and **Code**) and eight specialized agents.

Workflows guide the top-level manager's coordination, reasoning, and delegation patterns. They operate within OMP's native plugin architecture and respect host permissions and user approval settings.

## What is included

| Component | Path | Description |
| --- | --- | --- |
| Extension Entry | `src/index.js` | Registers `/workflow` commands and manages session workflow prompts and state. |
| Shared Policies | `rules/omfiles.md` | Static, always-applied multi-agent routing rules and tool/subagent safety policies (`alwaysApply: true`). |
| Workflows | `workflows/*.md` | Active workflow instructions for `normal`, `deep`, `cyber`, and `code`. |
| Specialist Agents | `agents/*.md` | Eight specialized agents with dedicated role definitions and restricted toolsets. |
| Config Examples | `config.example.yml`, `models.example.yml` | Optional reference templates for manager roles, approvals, per-call models, and custom providers. |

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

The plugin provides eight named specialist agents discovered automatically by OMP. The suggested managers are OpenAI GPT-6.2 Sol for Normal, Deep and Cyber, and Anthropic Claude Opus 5.5 for Code (see `config.example.yml`).

| Agent | Default Model Selector | Responsibility |
| --- | --- | --- |
| `code-scout` | `deeprelay/deeprelay/deepseek-v4.1-flash` (low) controller + Gemini 4 Hydrogen engine via `agy` | Repository exploration and execution-path investigation. |
| `code-builder` | `deeprelay/deeprelay/deepseek-v4.1-flash` (low) | Routine and moderately complex implementation, tests, build and lint fixes. |
| `agy-builder` | `deeprelay/deeprelay/deepseek-v4.1-flash` (low) controller + Antigravity engine (Gemini 4 Neon) via OMGUI delegate or `agy-run.sh builder` | Implementation by default, through the Antigravity engine; verifies the diff and runs the tests itself. |
| `code-reviewer` | `openai-codex/gpt-6.2-sol` | Independent primary code review. |
| `claude-critic` | `anthropic/claude-opus-5-5` | Cross-vendor second opinion, teaching, and secondary review. |
| `astra-expert` | `openai-codex/gpt-6.2-astra` | Rare escalation: architecture, system design, hard bugs, adjudication. |
| `cyber-blue` | `openai-codex/gpt-daybreak-blue-latest` | Defensive security analysis, threat hunting, and hardening. |
| `cyber-red` | `abliteration/abliterated-model-large-v2` | Authorized offensive-security and red-team analysis. |

`code-builder`, `agy-builder` and `code-scout`'s controller run on DeepSeek V4.1 Flash through a Deeprelay plan. `code-scout` sends explorations larger than 3 files or one package to Gemini 4 Hydrogen through the Antigravity CLI (`agy`) in read-only plan mode, on your Google subscription. `agy-builder` hands implementation to the same CLI (Gemini 4 Neon, accept-edits) or to OMGUI's delegate tool, then verifies the result. See [Deeprelay and Antigravity setup](#deeprelay-and-antigravity-setup).

### Permissions and Safety Boundaries

- **Tool restrictions:** `code-builder` and `agy-builder` are the only specialists authorized to mutate files or execute development commands; `agy-builder` does so through the Antigravity engine and answers for the result like `code-builder`. `cyber-red` may write only `.md` files the user explicitly asks for. All other specialists (`code-scout`, `code-reviewer`, `claude-critic`, `astra-expert`, `cyber-blue`) are strictly read-only.
- **Destructive commands:** only the top-level manager runs `git push`, `git reset --hard`, `git clean`, `rm -rf` or similar. Specialists never do.
- **Git delivery:** The top-level manager coordinates commits, pushes, and pull requests subject to explicit user direction. Specialists never independently commit or push.
- **Cybersecurity authorization:** Cyber workflows cover authorized defensive and red-team exercises. Scope boundaries provided by the user are strictly observed.
- **Agent Hub:** Press `Alt+A` to inspect running specialist sessions or conduct direct follow-up (such as direct communication with `cyber-red`).

## Deeprelay and Antigravity Setup

### Deeprelay (`code-builder`, `agy-builder`, `code-scout`'s controller, `smol`)

1. Subscribe to a [Deeprelay](https://deeprelay.ai) plan. DeepSeek V4.1 Flash is covered by the Base and Plus plans at 1× allowance.
2. Create an API key and store it in a `DEEPRELAY_API_KEY` user environment variable. Never put it in a config file.
3. Merge the `deeprelay` provider from `models.example.yml` into your `models.yml`, and `smol` from `config.example.yml` into your `config.yml`.
4. Restart OMP, and any app that launches it, from a fresh shell or the Start menu so it sees the new variable. Check with `omp models deeprelay`.

> Some Deeprelay models run on partner hardware outside the US, and Deeprelay does not say which. Read its data policy before sending private code.

### Antigravity CLI (`code-scout`'s and `agy-builder`'s engine)

Google's Antigravity Additional Terms (paragraph 6) allow running the unmodified Antigravity harness through its supported interfaces, including headless mode and calling it as a tool or subagent from another harness. They forbid reusing its credentials outside the CLI, modifying it, using it as a raw model proxy for another agent loop, and pooling one person's plan across users. `code-scout` and `agy-builder` stay inside those limits: they run the official `agy` binary through a rate-limited wrapper, in read-only plan mode for research and accept-edits mode for implementation.

1. Install the Antigravity CLI and sign in once with an interactive `agy` session.
2. Copy `bin/agy-run.sh` from this package to `~/.omp/agent/bin/agy-run.sh`. It fixes the model and mode per role (`scout` is read-only plan mode, `builder` is accept-edits), spaces out run starts, backs off after rate limiting, and stops all runs if `agy` reports an account problem.
3. If a workspace's toolchain is not on the default `PATH`, copy `bin/agy-env.map` to `~/.omp/agent/bin/agy-env.map` and list that workspace's directory prefix with the script that exports its environment, one tab-separated pair per line. The wrapper sources the longest matching script before a run, so `agy`'s own shells find `cargo`, `npm` or the project toolchain. A mapping for the author's Rust worktrees ships as an example.
4. Merge the `permissions` block from `agy-settings.example.json` into `~/.gemini/antigravity-cli/settings.json`. Headless `agy` cannot ask for approval, so it refuses any command that isn't on this list.
5. To stay within your subscription, set Antigravity's **AI Credit Overages** to **Never**. Scouting and building share your Antigravity quota with your own `agy` use.

`code-scout` works without `agy` too: when the engine is unavailable or refuses a run, it continues with its own read-only tools on Deeprelay. `agy-builder` never edits files as a fallback; it reports the refusal, and the manager can switch the task to `code-builder`.

## Optional Configuration and Providers

Installing the plugin does not alter your existing `config.yml` or `models.yml`. Example configuration files are provided for optional user opt-in:

### `config.example.yml`

Demonstrates role aliases and recommended settings:
- Configuring `modelRoles` (`default`, `DEEP`, `CYBER`, `CODE`) enables role-backed switching such as `/workflow code --model @CODE`.
- Sets `smol` to DeepSeek V4.1 Flash on Deeprelay, so OMP's built-in agents (including its own `scout`) and small background jobs stay cheap and run on the same model as `code-builder`.
- Keeps the account-login Google providers disabled; `code-scout` reaches Gemini through the `agy` CLI instead.
- Turns off per-call model overrides, so every agent runs on the model in its own definition.
- Demonstrates safe approval defaults (`tools.approvalMode: always-ask`, `tools.approval.computer: prompt`). Users may explicitly opt into `tools.approvalMode: yolo` for routine operations if desired.
- Configures agent session idle TTL (`task.agentIdleTtlMs: 1200000`).

To use these settings, merge the desired keys into your profile's `config.yml`.

### `models.example.yml`

Provides optional custom OpenAI-compatible provider definitions:
- `deeprelay` for `code-builder`, `agy-builder` and `code-scout`'s controller, and `smol`, with the key in `DEEPRELAY_API_KEY`.
- `abliteration` for `cyber-red`, with the key in `ABLITERATION_API_KEY`.
- Never commit secret credentials.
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

### Current agents and rules (December 2026)

The agents and rules are the author's live setup on OMP `19.3.0` on Windows. For this update:

- `node --test`: 26 passing tests, including a manifest check that every shipped agent and wrapper file is listed and present; the plugin code is unchanged.
- `npm pack --dry-run` ships the 22 intended files, now including `agents/agy-builder.md`, `bin/agy-run.sh`, `bin/agy-env.map` and `agy-settings.example.json`.
- In a live OMP session, `code-builder` ran on `deeprelay/deepseek-v4.1-flash` and fixed and tested a change. `code-scout`'s controller ran on Deeprelay and its `agy` engine answered a cross-crate question on `gemini-4-hydrogen-low` with `status: SUCCESS`. With `task.perCallModel: "off"`, OMP no longer offers a model override when starting an agent.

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
