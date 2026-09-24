#!/usr/bin/env python3
"""Validate and atomically manage NoraMusic task claims.

The task board is intentionally JSON so this tool uses only the Python
standard library. It does not overwrite an existing owner.
"""

from __future__ import annotations

import argparse
import datetime as dt
import fcntl
import json
import os
import secrets
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
BOARD = ROOT / "docs" / "开发计划文档" / "任务看板.json"
STATUSES = {
    "未开始",
    "可认领",
    "已认领",
    "进行中",
    "阻塞",
    "待评审",
    "已完成",
    "已取消",
}
OWNER_TYPES = {"human", "ai"}


def now_iso() -> str:
    return dt.datetime.now(dt.timezone.utc).astimezone().isoformat(timespec="seconds")


def load_board(handle=None) -> dict:
    if handle is None:
        return json.loads(BOARD.read_text(encoding="utf-8"))
    handle.seek(0)
    return json.load(handle)


def task_map(board: dict) -> dict:
    return {task["taskId"]: task for task in board.get("tasks", [])}


def validate(board: dict) -> list[str]:
    errors: list[str] = []
    tasks = board.get("tasks")
    if not isinstance(tasks, list):
        return ["tasks must be an array"]

    ids = [task.get("taskId") for task in tasks]
    if len(ids) != len(set(ids)):
        errors.append("duplicate taskId")

    by_id = task_map(board)
    for task in tasks:
        task_id = task.get("taskId", "<missing>")
        status = task.get("status")
        if status not in STATUSES:
            errors.append(f"{task_id}: invalid status {status!r}")
        for dependency in task.get("dependencies", []):
            if dependency not in by_id:
                errors.append(f"{task_id}: missing dependency {dependency}")

        owner_type = task.get("ownerType")
        owner_id = task.get("ownerId")
        claim_id = task.get("claimId")
        if owner_type is not None and owner_type not in OWNER_TYPES:
            errors.append(f"{task_id}: invalid ownerType {owner_type!r}")
        if any(value is not None for value in (owner_type, owner_id, claim_id)):
            if not all(value is not None for value in (owner_type, owner_id, claim_id)):
                errors.append(f"{task_id}: incomplete claim fields")
        if status == "已认领" and owner_id is None:
            errors.append(f"{task_id}: claimed task has no owner")
        if status == "可认领":
            incomplete = [
                dependency
                for dependency in task.get("dependencies", [])
                if by_id.get(dependency, {}).get("status") != "已完成"
            ]
            if incomplete:
                errors.append(
                    f"{task_id}: marked 可认领 but dependencies are incomplete: "
                    + ", ".join(incomplete)
                )

    visiting: set[str] = set()
    visited: set[str] = set()

    def visit(task_id: str) -> None:
        if task_id in visiting:
            errors.append(f"dependency cycle includes {task_id}")
            return
        if task_id in visited:
            return
        visiting.add(task_id)
        for dependency in by_id[task_id].get("dependencies", []):
            if dependency in by_id:
                visit(dependency)
        visiting.remove(task_id)
        visited.add(task_id)

    for task_id in by_id:
        visit(task_id)
    return sorted(set(errors))


def ready_tasks(board: dict) -> list[dict]:
    by_id = task_map(board)
    return [
        task
        for task in board["tasks"]
        if task["status"] == "可认领"
        and task.get("ownerId") is None
        and all(by_id[dep]["status"] == "已完成" for dep in task["dependencies"])
    ]


def atomic_update_claim(task_id: str, owner_type: str, owner_id: str) -> None:
    with BOARD.open("r+", encoding="utf-8") as handle:
        fcntl.flock(handle.fileno(), fcntl.LOCK_EX)
        board = load_board(handle)
        errors = validate(board)
        if errors:
            raise RuntimeError("\n".join(errors))
        by_id = task_map(board)
        task = by_id.get(task_id)
        if task is None:
            raise RuntimeError(f"unknown task: {task_id}")
        if task["status"] != "可认领":
            raise RuntimeError(f"{task_id} is not claimable: {task['status']}")
        if task.get("ownerId") is not None:
            raise RuntimeError(f"{task_id} is already claimed by {task['ownerId']}")
        incomplete = [
            dep
            for dep in task["dependencies"]
            if by_id[dep]["status"] != "已完成"
        ]
        if incomplete:
            raise RuntimeError(
                f"{task_id} has incomplete dependencies: {', '.join(incomplete)}"
            )

        claim_id = f"claim-{task_id}-{secrets.token_hex(4)}"
        claimed_at = now_iso()
        task.update(
            {
                "status": "已认领",
                "ownerType": owner_type,
                "ownerId": owner_id,
                "claimId": claim_id,
                "claimedAt": claimed_at,
                "claimReleasedAt": None,
            }
        )
        board["updatedAt"] = claimed_at
        history = task.setdefault("claimHistory", [])
        history.append(
            {
                "event": "claimed",
                "claimId": claim_id,
                "ownerType": owner_type,
                "ownerId": owner_id,
                "at": claimed_at,
            }
        )
        handle.seek(0)
        handle.truncate()
        json.dump(board, handle, ensure_ascii=False, indent=2)
        handle.write("\n")
        handle.flush()
        os.fsync(handle.fileno())
        fcntl.flock(handle.fileno(), fcntl.LOCK_UN)
        print(f"claimed {task_id} as {owner_type}:{owner_id} ({claim_id})")


def release_claim(task_id: str, reviewer: str) -> None:
    with BOARD.open("r+", encoding="utf-8") as handle:
        fcntl.flock(handle.fileno(), fcntl.LOCK_EX)
        board = load_board(handle)
        errors = validate(board)
        if errors:
            raise RuntimeError("\n".join(errors))
        task = task_map(board).get(task_id)
        if task is None:
            raise RuntimeError(f"unknown task: {task_id}")
        if task.get("ownerId") is None:
            raise RuntimeError(f"{task_id} has no active claim")
        if task["status"] not in {"已完成", "已取消"}:
            raise RuntimeError(f"{task_id} must be completed or cancelled before release")
        released_at = now_iso()
        task["claimReleasedAt"] = released_at
        task.setdefault("claimHistory", []).append(
            {
                "event": "released",
                "claimId": task.get("claimId"),
                "ownerType": task.get("ownerType"),
                "ownerId": task.get("ownerId"),
                "reviewer": reviewer,
                "at": released_at,
            }
        )
        task["ownerType"] = None
        task["ownerId"] = None
        task["claimId"] = None
        task["claimedAt"] = None
        board["updatedAt"] = released_at
        handle.seek(0)
        handle.truncate()
        json.dump(board, handle, ensure_ascii=False, indent=2)
        handle.write("\n")
        handle.flush()
        os.fsync(handle.fileno())
        fcntl.flock(handle.fileno(), fcntl.LOCK_UN)
        print(f"released {task_id} by {reviewer}")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--validate-all", action="store_true")
    parser.add_argument("--show-ready", action="store_true")
    parser.add_argument("--task")
    parser.add_argument("--owner")
    parser.add_argument("--owner-type", choices=sorted(OWNER_TYPES), default="ai")
    parser.add_argument("--claim", action="store_true")
    parser.add_argument("--release", action="store_true")
    parser.add_argument("--reviewer")
    args = parser.parse_args()

    try:
        board = json.loads(BOARD.read_text(encoding="utf-8"))
        errors = validate(board)
        if args.validate_all:
            if errors:
                print("\n".join(errors), file=sys.stderr)
                return 1
            print(f"valid: {len(board['tasks'])} tasks")

        if args.show_ready:
            for task in ready_tasks(board):
                print(f"{task['taskId']}\t{task['title']}")

        if args.task:
            task = task_map(board).get(args.task)
            if task is None:
                print(f"unknown task: {args.task}", file=sys.stderr)
                return 1
            if args.release:
                if not args.reviewer:
                    print("--reviewer is required with --release", file=sys.stderr)
                    return 2
                release_claim(args.task, args.reviewer)
            else:
                if not args.owner:
                    print("--owner is required when claiming/checking", file=sys.stderr)
                    return 2
                if errors:
                    print("\n".join(errors), file=sys.stderr)
                    return 1
                by_id = task_map(board)
                incomplete = [
                    dep
                    for dep in task["dependencies"]
                    if by_id[dep]["status"] != "已完成"
                ]
                if task["status"] != "可认领":
                    print(f"not claimable: {args.task} ({task['status']})", file=sys.stderr)
                    return 1
                if task.get("ownerId") is not None:
                    print(f"already claimed: {args.task}", file=sys.stderr)
                    return 1
                if incomplete:
                    print(
                        f"incomplete dependencies: {', '.join(incomplete)}",
                        file=sys.stderr,
                    )
                    return 1
                if args.claim:
                    atomic_update_claim(args.task, args.owner_type, args.owner)
                else:
                    print(f"claimable: {args.task} for {args.owner_type}:{args.owner}")
                    print("dry-run only; add --claim to write the board")
    except (OSError, json.JSONDecodeError, RuntimeError) as error:
        print(str(error), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
