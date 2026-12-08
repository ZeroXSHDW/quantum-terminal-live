---
description: Clean up refactoring tasks, remove dead code, and consolidate similar patterns for Quantum Terminal Live
---

# Refactor Clean

## Purpose

This command helps clean up after refactoring by removing dead code, consolidating similar patterns, and ensuring the codebase is tidy. It can identify unused imports, variables, functions, and other artifacts left behind after refactoring, with special support for Swift/iOS projects.

## Usage

```
/refactor-clean [--path <directory>] [--dry-run] [--report]
```

- `--path <directory>`: The directory to clean (defaults to current project root)
- `--dry-run`: Show what would be cleaned without making changes
- `--report`: Generate a refactoring report similar to `REFACTOR-CLEAN-REPORT.md`

## Workflow

1. **Scan the codebase** for unused imports, variables, and functions
2. **Identify dead code** left behind from recent refactoring
3. **Consolidate similar patterns** where appropriate (e.g., replacing `a()` helper with `.withAlpha()`)
4. **Present a summary** of changes to be made
5. **Apply safe fixes** automatically or prompt for review
6. **Generate optional report** documenting all changes

## Output

A report of:
- Unused imports removed
- Dead code eliminated
- Consolidated patterns
- Any warnings or items requiring manual review
- Generated report path (if `--report` flag used)

## Examples

```bash
# Clean the current project
/refactor-clean

# Clean a specific directory
/refactor-clean --path ./Sources

# Just preview what would be cleaned
/refactor-clean --dry-run

# Generate a full refactoring report
/refactor-clean --report
```

## Related

- [`REFACTOR-CLEAN-REPORT.md`](REFACTOR-CLEAN-REPORT.md) - Existing refactoring analysis report for this project
- `agents/refactor-clean.md` - Specialized agent workflow for refactoring tasks