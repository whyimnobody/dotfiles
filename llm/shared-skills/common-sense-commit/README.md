# common-sense-commit

Write concise, changelog-ready Conventional Commit messages.

## What it does

Generates commit messages in Conventional Commits format. Use a short imperative subject and concise `- ` bullets for meaningful changelog entries. Skip the body when the subject fully explains a small, single change. A final `BREAKING CHANGE:` or `BREAKING-CHANGE:` footer is allowed; other trailers and AI attribution are not.

Outputs only the message. Does not stage, commit, or amend.

## How to invoke

```
/common-sense-commit
```

Also triggers on phrases like "write a commit", "commit message", and "generate commit".

## Example output

Single change:

```
fix(claims): keep excess on amended claims
```

Breaking change:

```
feat(api): rename the checkout endpoint

- Move clients to `/v2/checkout`

BREAKING CHANGE: `/v1/orders` is no longer available
```

## See also

- [`SKILL.md`](./SKILL.md) — full LLM-facing instructions
- [Caveman README](../../README.md) — repo overview
