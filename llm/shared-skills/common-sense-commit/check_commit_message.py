#!/usr/bin/env python3
"""Check Polly Ops commit messages for changelog-ready Conventional Commits."""

from __future__ import annotations

import re
import sys
from pathlib import Path


SUBJECT_RE = re.compile(
    r"^(?P<type>feat|fix|refactor|perf|docs|test|chore|build|ci|style|revert)"
    r"(?:\([a-z0-9][a-z0-9._/-]*\))?!?: .+$"
)
TRAILER_RE = re.compile(
    r"^(?:-\s*)?(?:[A-Za-z0-9-]*-by|Refs|Closes|Fixes):\s+\S",
    re.IGNORECASE,
)
BREAKING_CHANGE_RE = re.compile(r"^BREAKING(?: |-)CHANGE:\s+\S")


def check(message: str) -> list[str]:
    lines = [line for line in message.splitlines() if not line.startswith("#")]
    while lines and not lines[-1].strip():
        lines.pop()

    if not lines or not lines[0].strip():
        return ["Commit message needs a Conventional Commit subject."]

    problems = []
    if not SUBJECT_RE.fullmatch(lines[0]):
        problems.append(
            "Subject must use Conventional Commits: "
            "<type>(optional-scope): <summary>."
        )

    body = lines[1:]

    breaking_indices = [
        index for index, line in enumerate(body) if BREAKING_CHANGE_RE.match(line)
    ]
    if len(breaking_indices) > 1:
        problems.append("Use at most one BREAKING CHANGE: footer.")

    breaking_index = breaking_indices[0] if breaking_indices else len(body)
    if breaking_index < len(body):
        if breaking_index == 0 or body[breaking_index - 1].strip():
            problems.append("Separate the breaking-change footer from the body with a blank line.")
        if breaking_index != len(body) - 1:
            problems.append("The breaking-change footer must be the final line of the message.")

    changelog_body = body[:breaking_index]
    while changelog_body and not changelog_body[0].strip():
        changelog_body.pop(0)
    while changelog_body and not changelog_body[-1].strip():
        changelog_body.pop()

    if changelog_body:
        if not changelog_body[0].startswith("- "):
            problems.append("Body content must be concise, changelog-ready '- ' bullets.")

        for line_number, line in enumerate(changelog_body, start=2):
            if not line.strip():
                continue
            if not line.startswith("- "):
                problems.append(f"Line {line_number} must start with '- '.")
            if TRAILER_RE.match(line):
                problems.append(f"Line {line_number} looks like a trailer; trailers are not allowed.")
            if BREAKING_CHANGE_RE.match(line.removeprefix("- ")):
                problems.append("Write the breaking change as a final footer, without a bullet.")

    return problems


def main() -> int:
    if len(sys.argv) != 2:
        print(f"Usage: {Path(sys.argv[0]).name} <commit-message-file>", file=sys.stderr)
        return 2

    try:
        message = Path(sys.argv[1]).read_text(encoding="utf-8")
    except OSError as error:
        print(f"Cannot read commit message: {error}", file=sys.stderr)
        return 2

    problems = check(message)
    if problems:
        print("Commit message rejected:", file=sys.stderr)
        for problem in problems:
            print(f"- {problem}", file=sys.stderr)
        print(
            "Use a Conventional Commit subject and concise '- ' body bullets. "
            "Only a final BREAKING CHANGE: or BREAKING-CHANGE: footer is allowed.",
            file=sys.stderr,
        )
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
