# OMFiles (`omp-omfiles`)

Native [Oh My Pi (OMP)](https://github.com/can1357/oh-my-pi) plugin providing selectable multi-agent workflows (**Normal**, **Deep**, **Cyber**, and **Code**) and twelve specialized agents.

Workflows guide the top-level manager's coordination, reasoning, and delegation patterns. They operate within OMP's native plugin architecture and respect host permissions and user approval settings.

## What is included

| Component | Path | Description |
| --- | --- | --- |
| Extension Entry | `src/index.js` | Registers `/workflow` commands and manages session workflow prompts and state. |
| Shared Policies | `rules/omfiles.md` | Static, always-applied multi-agent routing rules and tool/subagent safety policies (`alwaysApply: true`). |
| Workflows | `workflows/*.md` | Active workflow instructions for `normal`, `deep`, `cyber`, and `code`. |
| Specialist Agents | `agents/*.md` | Twelve specialized agents with dedicated role definitions and restricted toolsets. |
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
- Accepts concrete model selectors (e.g., `anthropic/claude-opus-5-6`) or user-configured role aliases (e.g., `@CODE`, `@DEEP`).
- If the selector cannot be resolved or the model change is refused by the host, the workflow mode remains unchanged and an error notification is emitted.

`--model` selects the model; use OMP's native thinking controls for reasoning effort. Selecting a workflow without `--model` never changes your model or thinking settings.

### Session Persistence

- Workflow mode is persisted per session branch under the record namespace `io.github.jarcur1.omfiles.workflow`.
- Only the workflow mode is stored. The plugin does not persist model selectors, respecting OMP's native session model restoration and manual `/model` selections.
- When switching sessions, branching, or navigating session trees, the latest valid mode for that branch is restored (defaulting to `normal` if no mode record exists on the branch).

## Specialist Agents

The plugin provides twelve named specialist agents discovered automatically by OMP. The suggested managers are OpenAI GPT-6.2 Sol for Normal, Deep and Cyber, and Anthropic Claude Opus 5.6 for Code (see `config.example.yml`).

| Agent | Default Model Selector | Responsibility |
| --- | --- | --- |
| `gem-scout` | `openai-codex/gpt-6.1-terra` (low) controller + Antigravity engine (Gemini Helium, low) via OMGUI delegate or `agy-run.sh scout` | Repository exploration and execution-path investigation (Antigravity pair). |
| `gem-builder` | `openai-codex/gpt-6.1-terra` (low) controller + Antigravity engine (Gemini Helium, high) via OMGUI delegate or `agy-run.sh builder` | Implementation, tests, build and lint fixes (Antigravity pair); verifies the diff and runs the tests itself. |
| `agy-builder` | `openai-codex/gpt-6.1-terra` (low) controller + Antigravity engine (Gemini Helium) via OMGUI delegate or `agy-run.sh builder` | The same job as an isolated, OMGUI-supervised Antigravity child. Not part of a pair. |
| `ds-scout` | `deeprelay/deeprelay/deepseek-v4.1-flash-1214` (low) | Read-only exploration with its own tools (DeepSeek pair). |
| `ds-builder` | `deeprelay/deeprelay/deepseek-v4.1-flash-1214` (high) | Implements, verifies and tests changes itself (DeepSeek pair). |
| `di-scout` | `deepinfra/Qwen/Qwen4-35B-A3B` (low) | Read-only exploration with its own tools (DeepInfra pair). |
| `di-builder` | `deepinfra/deepseek-ai/DeepSeek-V4.1-Flash-1214` (high) | Implements, verifies and tests changes itself (DeepInfra pair). |
| `code-reviewer` | `openai-codex/gpt-6.2-sol` | Independent primary code review. |
| `claude-critic` | `anthropic/claude-opus-5-6` | Cross-vendor second opinion, teaching, and secondary review. |
| `astra-expert` | `openai-codex/gpt-6.3-astra` | Rare escalation: architecture, system design, hard bugs, adjudication. |
| `cyber-blue` | `openai-codex/gpt-6.2-sol` (with Daybreak Blue access) | Defensive security analysis, threat hunting, and hardening. |
| `cyber-red` | `abliteration/abliterated-model-large-v2` | Authorized offensive-security and red-team analysis. |

Scouting and building go to one **active pair** at a time: Antigravity (`gem-scout`, `gem-builder`), DeepSeek (`ds-scout`, `ds-builder`) or DeepInfra (`di-scout`, `di-builder`). Two lines under **Active Scout and Builder** in `rules/omfiles.md` choose the pair, and everywhere else the rules say "the active scout" and "the active builder". The shipped default is the Antigravity pair. The Antigravity agents run a GPT-6.1 Terra controller that hands the work to Gemini Helium through the Antigravity CLI (`agy`) or OMGUI's delegate tool, on your Google subscription. The DeepSeek and DeepInfra agents do the work themselves: the DeepSeek pair on a Deeprelay plan, the DeepInfra pair billed per token to a prepaid DeepInfra balance. See [Deeprelay, DeepInfra and Antigravity setup](#deeprelay-deepinfra-and-antigravity-setup).

### Permissions and Safety Boundaries

- **Tool restrictions:** the builders (`gem-builder`, `ds-builder`, `di-builder` and `agy-builder`) are the only specialists authorized to mutate files or execute development commands; `gem-builder` and `agy-builder` do so through the Antigravity engine and answer for the result like the others. `cyber-red` may write only `.md` files the user explicitly asks for. All other specialists (`gem-scout`, `ds-scout`, `di-scout`, `code-reviewer`, `claude-critic`, `astra-expert`, `cyber-blue`) are strictly read-only.
- **Destructive commands:** only the top-level manager runs `git push`, `git reset --hard`, `git clean`, `rm -rf` or similar. Specialists never do.
- **Git delivery:** The top-level manager coordinates commits, pushes, and pull requests subject to explicit user direction. Specialists never independently commit or push.
- **Cybersecurity authorization:** Cyber workflows cover authorized defensive and red-team exercises. Scope boundaries provided by the user are strictly observed.
- **Agent Hub:** Press `Alt+A` to inspect running specialist sessions or conduct direct follow-up (such as direct communication with `cyber-red`).

## Deeprelay, DeepInfra and Antigravity Setup

### Deeprelay (`ds-scout`, `ds-builder`)

1. Subscribe to a [Deeprelay](https://deeprelay.ai) plan. DeepSeek V4.1 Flash is covered by the Base and Plus plans at 1× allowance; past the plan's caps, calls bill pay-as-you-go to your Deeprelay balance.
2. Create an API key and store it in a `DEEPRELAY_API_KEY` user environment variable. Never put it in a config file.
3. Merge the `deeprelay` provider from `models.example.yml` into your `models.yml`. Both agents use the pinned `deepseek-v4.1-flash-1214` snapshot, with a 65,536-token response cap.
4. Restart OMP, and any app that launches it, from a fresh shell or the Start menu so it sees the new variable. Check with `omp models deeprelay`.

> Some Deeprelay models run on partner hardware outside the US, and Deeprelay does not say which. Read its data policy before sending private code.

### DeepInfra (`di-scout`, `di-builder`)

1. Create a [DeepInfra](https://deepinfra.com) account and add a prepaid balance. There is no plan: every token, including cached context resent on each turn, is billed.
2. Create an API key and store it in a `DEEPINFRA_API_KEY` user environment variable. Never put it in a config file.
3. Merge the `deepinfra` provider from `models.example.yml` into your `models.yml`. `di-builder` uses the pinned `DeepSeek-V4.1-Flash-1214` snapshot, with a 65,536-token response cap so long reasoning isn't cut off.
4. Restart OMP from a fresh shell and check with `omp models deepinfra`.

### Antigravity CLI (the Antigravity pair's and `agy-builder`'s engine)

Google's Antigravity Additional Terms (paragraph 6) allow running the unmodified Antigravity harness through its supported interfaces, including headless mode and calling it as a tool or subagent from another harness. They forbid reusing its credentials outside the CLI, modifying it, using it as a raw model proxy for another agent loop, and pooling one person's plan across users. `gem-scout`, `gem-builder` and `agy-builder` stay inside those limits: they run the official `agy` binary through OMGUI's delegate tool or a rate-limited wrapper, read-only for research and with edits for implementation.

1. Install the Antigravity CLI and sign in once with an interactive `agy` session.
2. Copy `bin/agy-run.sh` from this package to `~/.omp/agent/bin/agy-run.sh`. It fixes the model and mode per role (`scout` is read-only plan mode, `builder` is accept-edits), spaces out run starts, backs off after rate limiting, and stops all runs if `agy` reports an account problem.
3. If a workspace's toolchain is not on the default `PATH`, copy `bin/agy-env.map` to `~/.omp/agent/bin/agy-env.map` and list that workspace's directory prefix with the script that exports its environment, one tab-separated pair per line. The wrapper sources the longest matching script before a run, so `agy`'s own shells find `cargo`, `npm` or the project toolchain. A mapping for the author's Rust worktrees ships as an example.
4. Merge the `permissions` block from `agy-settings.example.json` into `~/.gemini/antigravity-cli/settings.json`. Headless `agy` cannot ask for approval, so it refuses any command that isn't on this list.
5. To stay within your subscription, set Antigravity's **AI Credit Overages** to **Never**. Scouting and building share your Antigravity quota with your own `agy` use.

When the Antigravity engine is unavailable or refuses a run, `gem-scout` continues with its own read-only tools, while `gem-builder` and `agy-builder` never edit files as a fallback: they report the refusal, and the manager implements directly. The manager never switches the active pair on its own; you decide that.

## Optional Configuration and Providers

Installing the plugin does not alter your existing `config.yml` or `models.yml`. Example configuration files are provided for optional user opt-in:

### `config.example.yml`

Demonstrates role aliases and recommended settings:
- Configuring `modelRoles` (`default`, `DEEP`, `CYBER`, `CODE`) enables role-backed switching such as `/workflow code --model @CODE`.
- Sets `smol` to OpenAI GPT-6.1 Terra at low thinking, so OMP's built-in agents (including its own `scout`) and small background jobs stay cheap and match the Antigravity agents' controller.
- Keeps the account-login Google providers disabled; `gem-scout` reaches Gemini through the `agy` CLI instead.
- Turns off per-call model overrides, so every agent runs on the model in its own definition.
- Demonstrates safe approval defaults (`tools.approvalMode: always-ask`, `tools.approval.computer: prompt`). Users may explicitly opt into `tools.approvalMode: yolo` for routine operations if desired.
- Configures agent session idle TTL (`task.agentIdleTtlMs: 1200000`).

To use these settings, merge the desired keys into your profile's `config.yml`.

### `models.example.yml`

Provides optional custom OpenAI-compatible provider definitions:
- `deeprelay` for `ds-scout` and `ds-builder`, with the key in `DEEPRELAY_API_KEY`.
- `deepinfra` for `di-scout` and `di-builder`, with the key in `DEEPINFRA_API_KEY`.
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

The agents and rules match the author's live setup on Windows as of December 22, 2026: three scout/builder pairs with the Antigravity pair (`gem-scout`, `gem-builder`) active on Gemini Helium, `ds-scout`, `ds-builder` and `di-builder` on DeepSeek V4.1 Flash 1214, `cyber-blue` on GPT-6.2 Sol, Claude Opus 5.6 for Code Mode and `claude-critic`, and `astra-expert` on GPT-6.3 Astra. For this update:

- `node --test`: 26 passing tests, including the manifest check that every shipped agent is listed and present. The plugin code is unchanged.
- `npm pack --dry-run` ships 26 files, now including the four `ds-*` and `di-*` agents.
- `di-builder`'s model, `deepseek-ai/DeepSeek-V4.1-Flash-1214`, answered requests on DeepInfra, and in two side-by-side coding tasks against the 1017 snapshot it finished faster and used fewer tokens.
- The Antigravity agents' Terra controllers and the DeepSeek pair were not re-verified for this update.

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
