# Rules folder

- `01-universal-shared`: always-on shared standards, a directory symlink into the `.claude-shared/` catalog

If `.claude-shared/` is missing, the next session start makes it, or run
`sh .claude/attach-shared-claude-config.sessionstart-hook.sh`.
