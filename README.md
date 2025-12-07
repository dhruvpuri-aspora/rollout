# Branching Strategy Migration Script

Migrates repositories from the old branching strategy to the new one.

## Old Strategy
`stage-env-copy` → `stage-env` → `main`

## New Strategy
`sandbox` → `qa` → `pre-prod` → `main`

## Usage

### Single Repository

Run from inside the repository:
```bash
cd /path/to/repository
../migrate-branching-strategy.sh
```

## What It Does

1. Creates `qa` branch from `stage-env`
2. Creates `pre-prod` branch from `qa`
3. Creates `sandbox` branch from `stage-env-copy` (or `qa` if `stage-env-copy` doesn't exist)
4. Pushes all branches to remote

**Note**: Existing branches are preserved and not overwritten.
