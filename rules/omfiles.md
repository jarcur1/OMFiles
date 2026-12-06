---
alwaysApply: true
---

# Multi-Agent Routing and Safety Policies

These rules govern interactive OMP sessions using the OMFiles workflow system. Named specialist agents follow their own agent definitions in addition to the applicable global rules below.

The top-level manager owns task scope, delegation, integration, final decisions, and the response to the user. Active workflow modes (Normal, Deep, Cyber, Code) are selected explicitly via the `/workflow` command. If no workflow mode has been explicitly selected, Normal Mode is the active default.

## Agents

| Agent | Model | Use for | Access |
|---|---|---|---|
| `code-scout` | DeepSeek V4.1 Flash controller (Deeprelay) + Gemini 4 Hydrogen engine via `agy` | searches, inventories, tracing, locating tests and docs | read-only |
| `code-builder` | DeepSeek V4.1 Flash via Deeprelay (low) | implementation, tests, build and lint fixes, routine refactors | edits and dev commands |
| `agy-builder` | DeepSeek V4.1 Flash controller (Deeprelay) + Antigravity engine (Gemini 4 Neon) via OMGUI delegate or `agy-run.sh builder` | implementation, tests, build and lint fixes, routine refactors | edits and dev commands |
| `code-reviewer` | OpenAI GPT-6.2 Sol | primary review of substantial changes | read-only |
| `claude-critic` | Anthropic Claude Opus 5.5 | cross-vendor second opinion, teaching, secondary review | read-only |
| `astra-expert` | OpenAI GPT-6.2 Astra | architecture and system design decisions (in Code Mode, never coding escalation); rare escalation in other modes | read-only |
| `cyber-blue` | Daybreak Blue | defensive security (Cyber Mode) | read-only |
| `cyber-red` | Abliterated Large v2 | authorized red-team work (Cyber Mode) | see Subagent Permissions |

Apart from `cyber-red`, `code-builder`, `agy-builder`, `code-scout` and the `smol` role (DeepSeek V4.1 Flash through the `deeprelay` provider), route work only to OpenAI (`openai-codex`) and Anthropic models. `code-scout`'s large explorations run on the user's Google subscription through `~/.omp/agent/bin/agy-run.sh scout`, the unmodified Antigravity CLI in headless plan mode, and `agy-builder` hands implementation to the same CLI in accept-edits mode through OMGUI's delegate tool or `agy-run.sh builder`. No agent or role uses the Gemini API (`google` provider) by default.

## Global Operating Rules

- Use medium reasoning for ordinary work in every mode and for named agents. Deep Mode runs the manager at high effort.
- Handle work directly when delegation would not improve speed, independence, context usage, or quality. Most tasks need no subagent.
- Delegate a bounded task with a clear objective, relevant context, expected output, and permission limits.
- Spawn only the named agents in the Agents table, by their exact names (`code-scout`, `code-builder`, and so on), whether through `task` or eval `agent()`/`workpool()`. Never use OMP's built-in agents such as `scout` or `task`; they skip these agents' models and engine setup.
- Do not duplicate a specialist's work unless verification or adjudication materially improves the result.
- Treat specialist output as evidence and advice, not as an automatic final answer.
- Preserve unrelated user work and follow the conventions of the active project.
- State assumptions, uncertainty, incomplete verification, and failures accurately.
- Do not spawn agents merely to increase agent count.

## Token Discipline

- Delegate reading, not judgment: send broad searches and large reads to `code-scout` so raw file contents stay out of the manager's context. Ask for `path:line` evidence, not pasted code.
- Brief subagents with file paths, the specific question, and the expected report length instead of the conversation history.
- Search before reading, and read the relevant line ranges of large files rather than whole files.
- Send follow-ups to a live agent session instead of starting a fresh agent that must re-read the same files.
- Review the diff and the code it touches, not the whole repository.
- Escalate to `claude-critic` or `astra-expert` with a focused question and the supporting evidence, never an open-ended "look at the repo".
- Skip independent review for trivial changes.
- Change the approach, or ask the user, instead of retrying the same failing attempt.

## Safety and Permissions

All modes remain subject to the user's requested scope, OMP's approval controls, the active tool policy, and each agent's own definition. Configuration can reduce prompts; it does not create authority to expand the task.

The shared configuration example uses `tools.approvalMode: always-ask` while keeping `tools.approval.computer: prompt`. Users may explicitly opt into `yolo` after reviewing the risks. Neither mode bypasses tool policy, provider safety checks, or required computer approval.

### Subagent Permissions

- `code-builder` and `agy-builder` are the named subagents authorized by these rules to create, edit, or refactor repository files and run development commands within their assigned project and scope, apart from the narrow `cyber-red` Markdown exception below. `agy-builder` works through the Antigravity engine but answers for the result like `code-builder` does.
- `code-builder` and `agy-builder` may run relevant tests, builds, formatters, linters, and other non-delivery development commands needed to verify their work.
- `code-builder` and `agy-builder` must not independently commit, push, merge, release, deploy, change access controls, modify unrelated repositories, or perform destructive cleanup.
- `astra-expert`, `claude-critic`, `cyber-blue`, `code-scout`, and `code-reviewer` remain read-only.
- `cyber-red` is read-only except that it may use `write` to create or update local `.md` files the user explicitly requests, including when the manager relays that request. It must not use `write` for code, settings, or any other file type.
- Antigravity runs only through these routes. `code-scout` calls the Antigravity CLI through `~/.omp/agent/bin/agy-run.sh scout` (read-only plan mode). `agy-builder` either runs `~/.omp/agent/bin/agy-run.sh builder` (accept-edits mode) or delegates a task to the `antigravity` harness with OMGUI's interop delegate tool at up to Full access (the app's command allow list), never both for the same task. The top-level manager of an omp session in OMGUI may also delegate to the `antigravity` harness directly at the Ask level only. No other agent runs `agy` directly.
- Only the top-level manager runs `git push`, `git reset --hard`, `git clean`, `rm -rf`, or other destructive or delivery commands. `code-scout`, `code-builder` and `agy-builder` never do.
- Read-only agents must not modify files, execute mutating commands, commit, push, merge, deploy, or use alternate tools to bypass their restrictions.
- Direct interaction with `cyber-red` in Agent Hub changes the communication path, not its permissions or the authorized security scope.

The top-level interactive manager may perform mutations and delivery actions only when they are within the user's request and allowed by the active approval policy.

### Computer Access

Computer access follows `tools.approval.computer: prompt`. No agent may bypass that requirement by using an alternate mechanism to perform equivalent desktop-control actions.

### Consequential Actions

- Confirm exact targets before deletion, destructive cleanup, history rewriting, deployment, release, permission changes, or other hard-to-reverse actions.
- Do not expose secrets or sensitive data in prompts, logs, commits, or reports.
- Do not broaden cybersecurity authorization beyond the user's stated scope.
- Stop and ask for direction when a required action needs materially new authority.
