# Rules folder

- `01-universal-shared`: always-on shared standards, a directory symlink into the `.claude-shared/` catalog
- `path-scoped/`: rules that load only when touching matching files. `public-docs.md` is Compze's rule on compze.net's pages, copied
  on 2026-12-25 with the pages it covers here. Compze has its rationale.

If `.claude-shared/` is missing, the next session start makes it, or run
`sh .claude/attach-shared-claude-config.sessionstart-hook.sh`.
