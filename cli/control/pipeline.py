from __future__ import annotations

import re
import subprocess
import time
from dataclasses import dataclass, field
from pathlib import Path

import yaml

from .models import DEFAULT_MODEL
from .process_manager import ProcessManager
from .queue import TaskQueue

_POLL_INTERVAL = 2  # seconds between agent status checks

_SYSTEM_AGENT = "system"

_BUILTIN_ACTIONS: dict[str, str] = {
    "merge_to_develop": (
        "git checkout develop && git merge --no-ff {branch} && git push origin develop"
    ),
}


def resolve_system_action(action: str, octopus_dir: Path) -> str | None:
    """Return the shell script for a system action name, or None if not found.

    Checks .octopus/system_actions.yml first, then falls back to built-ins.
    """
    actions_file = octopus_dir / "system_actions.yml"
    if actions_file.exists():
        data = yaml.safe_load(actions_file.read_text()) or {}
        if action in data:
            return str(data[action])
    return _BUILTIN_ACTIONS.get(action)


def run_system_action(action: str, octopus_dir: Path, branch: str) -> int:
    """Execute a system action script. Returns the exit code.

    Raises ValueError if the action is not defined.
    """
    script_template = resolve_system_action(action, octopus_dir)
    if script_template is None:
        raise ValueError(
            f"System action '{action}' is not defined. "
            "Add it to .octopus/system_actions.yml or use a built-in action "
            f"({', '.join(_BUILTIN_ACTIONS)})."
        )
    script = script_template.replace("{branch}", branch)
    result = subprocess.run(script, shell=True)
    return result.returncode


@dataclass
class PipelineTask:
    id: str
    agent: str
    depends_on: list[str]
    skill: str | None
    body: str
    status: str = "waiting"  # waiting | running | done | skipped | failed


def parse_pipeline_frontmatter(plan_path: Path) -> tuple[dict, list[PipelineTask]]:
    """Read plan Markdown and return (meta dict, list of PipelineTask).

    Raises ValueError if the plan has no pipeline: frontmatter block.
    """
    text = plan_path.read_text()
    if not text.startswith("---"):
        raise ValueError(f"{plan_path}: no YAML frontmatter found — pipeline: block required")

    end = text.index("---", 3)
    meta = yaml.safe_load(text[3:end].strip()) or {}

    if "tasks" not in meta:
        raise ValueError(
            f"{plan_path}: frontmatter has no 'tasks' block — pipeline: block required. "
            "Run /octopus:doc-plan with pipeline support to generate it."
        )

    # Extract task bodies from lines like: - [ ] **t1** — description
    body_pattern = re.compile(r"- \[[ x]\] \*\*(\w+)\*\*\s*[—\-]\s*(.+)")
    bodies: dict[str, str] = {
        m.group(1): m.group(2).strip()
        for m in body_pattern.finditer(text)
    }

    tasks = [
        PipelineTask(
            id=t["id"],
            agent=t.get("agent", "backend-specialist"),
            depends_on=t.get("depends_on") or [],
            skill=t.get("skill"),
            body=bodies.get(t["id"], t["id"]),
        )
        for t in meta["tasks"]
    ]
    return meta, tasks


class PipelineRunner:
    def __init__(self, plan_path: Path, octopus_dir: Path):
        self.plan_path = plan_path
        self.pm = ProcessManager(octopus_dir)
        self._octopus_dir = octopus_dir
        self._meta, self._tasks = parse_pipeline_frontmatter(plan_path)

    # ── DAG helpers ────────────────────────────────────────────────────────

    def _ready_tasks(self) -> list[PipelineTask]:
        done_ids = {t.id for t in self._tasks if t.status in ("done", "skipped")}
        return [
            t for t in self._tasks
            if t.status == "waiting"
            and all(dep in done_ids for dep in t.depends_on)
        ]

    def _running_agents(self) -> set[str]:
        return {t.agent for t in self._tasks if t.status == "running"}

    @staticmethod
    def _current_branch() -> str:
        try:
            result = subprocess.run(
                ["git", "rev-parse", "--abbrev-ref", "HEAD"],
                capture_output=True, text=True, timeout=5,
            )
            return result.stdout.strip() or "HEAD"
        except Exception:
            return "HEAD"

    # ── Plan file mutation ─────────────────────────────────────────────────

    def _update_checkbox(self, task_id: str) -> None:
        text = self.plan_path.read_text()
        updated = re.sub(
            rf"- \[ \] (\*\*{re.escape(task_id)}\*\*)",
            r"- [x] \1",
            text,
        )
        self.plan_path.write_text(updated)

    # ── Prompt construction ────────────────────────────────────────────────

    def _build_prompt(self, task: PipelineTask) -> str:
        if not task.skill:
            return task.body
        cmd = task.skill if ":" in task.skill else f"octopus:{task.skill}"
        return f"/{cmd} {task.body}".strip()

    # ── Execution loop ─────────────────────────────────────────────────────

    def run(self) -> bool:
        """Drive the pipeline to completion. Returns True if all tasks succeeded."""
        model = self._meta.get("model", DEFAULT_MODEL)
        pipeline_start = time.time()
        task_started: dict[str, float] = {}

        while True:
            busy_agents = self._running_agents()

            for task in self._ready_tasks():
                if task.agent in busy_agents:
                    continue
                print(f"  → {task.id}  {task.agent}  {task.body[:60]}", flush=True)
                if task.agent == _SYSTEM_AGENT:
                    # Synchronous execution — no subprocess to poll
                    t_start = time.time()
                    branch = self._current_branch()
                    try:
                        code = run_system_action(task.body, self._octopus_dir, branch)
                    except ValueError as exc:
                        print(f"  ✗ {task.id}  system  {exc}", flush=True)
                        task.status = "failed"
                        continue
                    elapsed = int(time.time() - t_start)
                    task.status = "done" if code == 0 else "failed"
                    icon = "✓" if task.status == "done" else "✗"
                    print(f"  {icon} {task.id}  system  {elapsed}s", flush=True)
                    if task.status == "done":
                        self._update_checkbox(task.id)
                    continue
                prompt = self._build_prompt(task)
                self.pm.launch(role=task.agent, prompt=prompt, model=model, isolate=True)
                task.status = "running"
                task_started[task.id] = time.time()
                busy_agents.add(task.agent)

            for task in [t for t in self._tasks if t.status == "running"]:
                code = self.pm.exit_code(task.agent)
                if code is None:
                    continue
                elapsed = int(time.time() - task_started.get(task.id, time.time()))
                task.status = "done" if code == 0 else "failed"
                if task.status == "done":
                    self._update_checkbox(task.id)
                    print(f"  ✓ {task.id}  {task.agent}  {elapsed}s", flush=True)
                else:
                    print(f"  ✗ {task.id}  {task.agent}  {elapsed}s", flush=True)

            all_terminal = all(
                t.status in ("done", "skipped", "failed") for t in self._tasks
            )
            if all_terminal:
                break

            still_running = any(t.status == "running" for t in self._tasks)
            has_ready = bool(self._ready_tasks())
            if not still_running and not has_ready:
                break

            time.sleep(_POLL_INTERVAL)

        pipeline_ok = all(t.status in ("done", "skipped") for t in self._tasks)
        total_elapsed = int(time.time() - pipeline_start)

        if pipeline_ok:
            print(f"\n✓ pipeline done  {total_elapsed}s", flush=True)
        else:
            failed_ids = [t.id for t in self._tasks if t.status == "failed"]
            print(f"\n✗ pipeline failed  {total_elapsed}s  ({', '.join(failed_ids)} failed)", flush=True)

        if not pipeline_ok:
            return False

        return self.run_review_gate()

    def run_review_gate(self) -> bool:
        """Dispatch reviewer agent if review_skill is configured. Returns True if passed."""
        pipeline_cfg = self._meta.get("pipeline", {})
        review_skill = pipeline_cfg.get("review_skill")
        if not review_skill:
            return True

        model = self._meta.get("model", DEFAULT_MODEL)
        cmd = review_skill if ":" in review_skill else f"octopus:{review_skill}"
        prompt = f"/{cmd}"
        self.pm.launch(role="reviewer", prompt=prompt, model=model, isolate=False)

        while True:
            code = self.pm.exit_code("reviewer")
            if code is not None:
                return code == 0
            time.sleep(_POLL_INTERVAL)


def main(args: list[str] | None = None) -> None:
    import sys

    argv = args if args is not None else sys.argv[1:]
    dry_run = "--dry-run" in argv
    plan_args = [a for a in argv if not a.startswith("--")]

    if not plan_args:
        print("Usage: python3 -m cli.control.pipeline <plan.md> [--dry-run]")
        sys.exit(1)

    plan_path = Path(plan_args[0])
    if not plan_path.exists():
        print(f"Error: plan file not found: {plan_path}")
        sys.exit(1)

    octopus_dir = Path(".octopus")
    octopus_dir.mkdir(exist_ok=True)

    runner = PipelineRunner(plan_path, octopus_dir)

    if dry_run:
        print(f"[dry-run] Pipeline: {plan_path}")
        for t in runner._tasks:
            print(f"  {t.id}  agent={t.agent}  depends_on={t.depends_on}")
        sys.exit(0)

    success = runner.run()
    sys.exit(0 if success else 1)


if __name__ == "__main__":
    main()
