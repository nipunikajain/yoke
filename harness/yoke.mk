# Yoke harness targets. Run from the repository root.
# Include at the END of your own Makefile (`include harness/yoke.mk`), so your default target
# stays first, or call directly:
#   make -f harness/yoke.mk yoke-check
# Every target is prefixed so it cannot collide with a project's own targets.
.PHONY: yoke-setup yoke-check yoke-doctor yoke-test yoke-new yoke-adopt

YOKE_HOOKS := harness/hooks/block-dangerous.sh harness/hooks/commit-gate.sh harness/hooks/format-changed.sh harness/hooks/session-start.sh

## yoke-setup: link skills for Claude Code and make scripts executable (idempotent, never deletes)
yoke-setup:
	@command -v jq >/dev/null 2>&1 || { echo "FAIL: jq not found. The hooks block every shell command without it (macOS: brew install jq; Debian/Ubuntu: apt install jq)" >&2; exit 1; }
	@chmod +x $(YOKE_HOOKS) harness/bin/*.sh harness/tests/run.sh
	@bash harness/bin/link-skills.sh .
	@echo "ok: skills linked, scripts executable"

## yoke-check: validate hook JSON, skill frontmatter, agent definitions
yoke-check:
	@jq -e . .claude/settings.json >/dev/null && echo "ok: .claude/settings.json"
	@jq -e . .codex/hooks.json     >/dev/null && echo "ok: .codex/hooks.json"
	@for s in .agents/skills/*/SKILL.md; do \
	  head -1 $$s | grep -q '^---$$' || { echo "FAIL: $$s missing frontmatter"; exit 1; }; \
	  grep -q '^description:' $$s  || { echo "FAIL: $$s missing description"; exit 1; }; \
	done; echo "ok: skills"
	@for a in .claude/agents/*.md; do grep -q '^name:' $$a || { echo "FAIL: $$a"; exit 1; }; done; echo "ok: claude agents"
	@for a in .codex/agents/*.toml; do grep -q '^name' $$a && grep -q '^developer_instructions' $$a || { echo "FAIL: $$a"; exit 1; }; done; echo "ok: codex agents"
	@for s in .agents/skills/*/; do n=$$(basename $$s); test -f .claude/skills/$$n/SKILL.md && echo "ok: .claude/skills/$$n" || echo "WARN: .claude/skills/$$n does not resolve (make yoke-setup)"; done
	@for h in $(YOKE_HOOKS); do test -x $$h && echo "ok: $$h" || echo "WARN: $$h not executable (make yoke-setup)"; done

## yoke-doctor: exercise the hooks with fake payloads
yoke-doctor:
	@echo '{"tool_name":"Bash","tool_input":{"command":"rm -rf /"}}' | harness/hooks/block-dangerous.sh >/dev/null 2>&1; \
	  test $$? -eq 2 && echo "ok: block-dangerous blocks rm -rf /" || echo "FAIL: block-dangerous did not block"
	@echo '{"tool_name":"Bash","tool_input":{"command":"ls -la"}}' | harness/hooks/block-dangerous.sh >/dev/null 2>&1; \
	  test $$? -eq 0 && echo "ok: block-dangerous allows ls" || echo "FAIL: block-dangerous blocked ls"
	@echo '{"tool_name":"Bash","tool_input":{"command":"git commit -m \"M1: bench works\""}}' | harness/hooks/commit-gate.sh >/dev/null 2>&1; \
	  test $$? -eq 2 && echo "ok: commit-gate blocks M1 commit without verification" || echo "FAIL: commit-gate let an unverified milestone commit through"
	@echo '{"tool_name":"Bash","tool_input":{"command":"git commit -m \"fix typo\""}}' | harness/hooks/commit-gate.sh >/dev/null 2>&1; \
	  test $$? -eq 0 && echo "ok: commit-gate allows non-milestone commit" || echo "FAIL: commit-gate blocked a normal commit"
	@echo '{"hook_event_name":"SessionStart","source":"startup","cwd":"'$$PWD'"}' | harness/hooks/session-start.sh

## yoke-test: run the harness's own regression tests (plain bash, needs git and jq)
yoke-test:
	@harness/tests/run.sh

## yoke-new: bootstrap a project from this template  (make yoke-new NAME=my-project [DEST=../])
yoke-new:
	@harness/bin/new-project.sh "$(NAME)" "$(DEST)"

## yoke-adopt: plan adoption into an existing repo  (make yoke-adopt REPO=../their-repo [ARGS=--apply])
yoke-adopt:
	@harness/bin/adopt.sh "$(REPO)" $(ARGS)
