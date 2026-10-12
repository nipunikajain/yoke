# yoke — cross-agent harness template
.PHONY: setup check doctor new clean-links

SHELL := /bin/bash
HOOKS := harness/hooks/block-dangerous.sh harness/hooks/commit-gate.sh harness/hooks/format-changed.sh harness/hooks/session-start.sh

## setup: create tool symlinks and make hook scripts executable (idempotent)
setup: clean-links
	@ln -s ../.agents/skills .claude/skills
	@chmod +x $(HOOKS) harness/bin/*.sh
	@command -v jq >/dev/null || echo "WARN: jq not found; hooks need it (brew install jq)"
	@echo "ok: .claude/skills -> .agents/skills, hooks executable"

clean-links:
	@rm -rf .claude/skills

## check: validate hook JSON, skill frontmatter, agent definitions
check:
	@jq -e . .claude/settings.json >/dev/null && echo "ok: .claude/settings.json"
	@jq -e . .codex/hooks.json     >/dev/null && echo "ok: .codex/hooks.json"
	@for s in .agents/skills/*/SKILL.md; do \
	  head -1 $$s | grep -q '^---$$' || { echo "FAIL: $$s missing frontmatter"; exit 1; }; \
	  grep -q '^description:' $$s  || { echo "FAIL: $$s missing description"; exit 1; }; \
	done; echo "ok: skills"
	@for a in .claude/agents/*.md; do grep -q '^name:' $$a || { echo "FAIL: $$a"; exit 1; }; done; echo "ok: claude agents"
	@for a in .codex/agents/*.toml; do grep -q '^name' $$a && grep -q '^developer_instructions' $$a || { echo "FAIL: $$a"; exit 1; }; done; echo "ok: codex agents"
	@test -L .claude/skills && echo "ok: .claude/skills symlink" || echo "WARN: run make setup"
	@for h in $(HOOKS); do test -x $$h && echo "ok: $$h" || echo "WARN: $$h not executable (make setup)"; done

## doctor: exercise the hooks with fake payloads
doctor:
	@echo '{"tool_name":"Bash","tool_input":{"command":"rm -rf /"}}' | harness/hooks/block-dangerous.sh >/dev/null 2>&1; \
	  test $$? -eq 2 && echo "ok: block-dangerous blocks rm -rf /" || echo "FAIL: block-dangerous did not block"
	@echo '{"tool_name":"Bash","tool_input":{"command":"ls -la"}}' | harness/hooks/block-dangerous.sh >/dev/null 2>&1; \
	  test $$? -eq 0 && echo "ok: block-dangerous allows ls" || echo "FAIL: block-dangerous blocked ls"
	@echo '{"tool_name":"Bash","tool_input":{"command":"git commit -m \"M1: bench works\""}}' | harness/hooks/commit-gate.sh >/dev/null 2>&1; \
	  test $$? -eq 2 && echo "ok: commit-gate blocks M1 commit without verification" || echo "FAIL: commit-gate let an unverified milestone commit through"
	@echo '{"tool_name":"Bash","tool_input":{"command":"git commit -m \"fix typo\""}}' | harness/hooks/commit-gate.sh >/dev/null 2>&1; \
	  test $$? -eq 0 && echo "ok: commit-gate allows non-milestone commit" || echo "FAIL: commit-gate blocked a normal commit"
	@echo '{"hook_event_name":"SessionStart","source":"startup","cwd":"'$$PWD'"}' | harness/hooks/session-start.sh

## new: bootstrap a project from this template  (make new NAME=my-project [DEST=../])
new:
	@harness/bin/new-project.sh "$(NAME)" "$(DEST)"
