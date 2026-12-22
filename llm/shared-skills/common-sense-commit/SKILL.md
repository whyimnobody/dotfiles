---
name: common-sense-commit
description: >
  Write concise, changelog-ready Conventional Commit messages. Use when the user asks for a commit
  message or invokes /common-sense-commit.
---

Write a commit message with a Conventional Commit subject and a concise, useful body when the
change needs more context than the subject can carry. Body bullets should be clear enough to use
as generated changelog content.

## Format

**Subject:**
- `<type>(<scope>): <imperative summary>`; scope is optional
- Types: `feat`, `fix`, `refactor`, `perf`, `docs`, `test`, `chore`, `build`, `ci`, `style`, `revert`
- Use imperative mood and no trailing period
- Keep it short while identifying the change

**Body:**
- Use concise `- ` bullets, each describing a meaningful change or outcome
- Include useful context that belongs in a changelog; omit implementation trivia and repetition
- Skip the body when the subject fully explains a small, single change
- Do not add prose paragraphs or wrap a bullet onto continuation lines

**Trailers:**
- `BREAKING CHANGE: <description>` or its equivalent `BREAKING-CHANGE: <description>` is the only
  allowed trailer; put it after a blank line at the end of the message
- Do not add `Co-authored-by`, `Assisted-by`, `Generated-by`, issue references, or other trailers
- Do not add AI attribution
- Explain breaking changes in either footer spelling; `!` in the subject is also allowed

## Examples

Single change:
```
fix(claims): keep excess on amended claims
```

Several useful changelog entries:
```
feat(workbench): add permission matrix and pinned roles

- Show role permissions in a searchable matrix
- Keep frequently used roles pinned in the role picker
- Add reinsurance detail pages for policy review
```

Breaking change:
```
feat(api): rename the checkout endpoint

- Move clients to `/v2/checkout`

BREAKING CHANGE: `/v1/orders` is no longer available
```

## Checker

The adjacent `check_commit_message.py` script checks Conventional Commit subjects, bullet bodies,
and the trailer policy. Use it to validate a prepared message when needed.

## Boundaries

Only generate the commit message. Do not stage files, create a commit, amend history, or append
agent-added trailers. A `BREAKING CHANGE:` footer is allowed. Output the message in a code block ready to paste.
