# Branching Strategy Migration Script

This script helps migrate repositories from the old branching strategy to the new one.

## Old Branching Strategy

- `stage-env-copy` → devs merge directly → deploys to dev
- PR from `stage-env-copy` to `stage-env` → deploys to stage
- PR from `stage-env` to `main`

## New Branching Strategy

- `sandbox` → devs merge directly → deploys to dev
- PR from feature branches (checked out from `pre-prod`) to `qa` → deploys to stage
- PR from `qa` to `pre-prod`
- PR from `pre-prod` to `main`

**Important**: Feature branches should be checked out from `pre-prod` (source of truth).

## Usage

### Migrate a Single Repository

**Option 1**: Run the script from within the repository directory:

```bash
cd /path/to/repository
/path/to/rollout/migrate-branching-strategy.sh
```

**Option 2**: Run the script from the rollout directory, passing the repo path:

```bash
cd /path/to/rollout
./migrate-branching-strategy.sh ./sample-branching-repo
```

### Migrate Multiple Repositories

1. Create a file listing all repository paths (one per line). You can use **relative or absolute paths**:

```bash
# Example repos.txt (using relative paths)
sample-branching-repo
../other-repo
./another-repo

# Or using absolute paths
# /Users/dhruvpuri/Documents/Code/repo1
# /Users/dhruvpuri/Documents/Code/repo2
```

**Note**: Relative paths are resolved relative to the repos file's directory.

2. Run the script with the repos file:

```bash
./migrate-branching-strategy.sh repos.txt
```

### Migrate a Specific Repository (from outside the repo)

You can also run the script on a specific repository by navigating to it first:

```bash
cd /path/to/repository
/path/to/rollout/migrate-branching-strategy.sh
```

## What the Script Does

The script follows the migration order:

1. **Creates `qa` branch** from `stage-env` (required - script will error if `stage-env` doesn't exist)
2. **Creates `pre-prod` branch** from `qa` (follows promotion flow: qa → pre-prod → main)
3. **Creates `sandbox` branch** from `stage-env-copy` (preserves existing `stage-env-copy` branch)
   - If `stage-env-copy` doesn't exist, creates `sandbox` from `qa` as fallback
4. **Pushes all branches** to remote origin

**Important**: The script creates a copy of `stage-env-copy` as `sandbox` rather than renaming it, so existing workflows and references to `stage-env-copy` continue to work.

## Branch Creation Logic

- **`sandbox`**: Created as a copy from `stage-env-copy` (preserves existing branch). If `stage-env-copy` doesn't exist, created from `qa` as fallback.
- **`qa`**: Must be created from `stage-env`. Script will error if `stage-env` doesn't exist.
- **`pre-prod`**: Created from `qa` (following the promotion flow: qa → pre-prod → main)
- If a branch already exists, the script skips creation (won't overwrite)
- **`stage-env-copy` is preserved** - not renamed or deleted, so existing workflows continue to work

## After Migration

1. **Update CI/CD pipelines** to use new branch names:
   - `sandbox` → dev environment
   - `qa` → stage environment
   - `pre-prod` → pre-prod environment
   - `main` → production

2. **Set up branch protection rules**:
   ```bash
   # Preview what would be configured (plan mode - default)
   ./setup-branch-protection.sh --plan
   
   # Actually configure branch protection (apply mode)
   ./setup-branch-protection.sh --apply
   
   # Configure protection for multiple repositories
   ./setup-branch-protection.sh --apply repos.txt
   ```
   
   This sets up protection according to the migration document:
   - **`main`**: Require PRs, CODEOWNERS approval, CI checks, prevent force pushes/deletion
   - **`pre-prod`**: Require PRs, CODEOWNERS approval, CI checks mandatory, no direct pushes
   - **`qa`**: Require PRs, CI checks, QA/codeowner review, no force pushes, deletable
   - **`sandbox`**: Minimal protection, allow direct pushes, force pushes allowed
   - **`stage-env-copy`, `stage-env`**: Set to read-only (locked)

3. **Inform team members**:
   - Feature branches should be checked out from `pre-prod`
   - New PR workflow: feature → `qa` → `pre-prod` → `main`

4. **Update existing PRs** to point to new branches:
   ```bash
   # Preview what would be updated (plan mode - default)
   ./update-prs-to-new-branches.sh --plan
   
   # Actually update the PRs (apply mode)
   ./update-prs-to-new-branches.sh --apply
   
   # Update PRs for multiple repositories
   ./update-prs-to-new-branches.sh --apply repos.txt
   ```
   
   This will update:
   - PRs targeting `stage-env-copy` → `sandbox`
   - PRs targeting `stage-env` → `qa`
   - PRs targeting `main` → remain as `main`
   
   **Note**: The script defaults to `--plan` mode for safety. Use `--apply` to actually make changes.

5. **Optional cleanup** (after confirming everything works):
   - Archive or delete old branches (`stage-env-copy`, `stage-env`) if no longer needed

## Safety Features

- Script exits on errors (set -e)
- Checks if branches exist before creating
- Preserves your current branch
- Fetches latest changes before migration
- Provides colored output for better visibility

## Updating Existing PRs

After migration, use the `update-prs-to-new-branches.sh` script to automatically update existing PRs:

### Prerequisites

- GitHub CLI (`gh`) must be installed: https://cli.github.com/
- Authenticated with GitHub: `gh auth login`

### Usage

```bash
# Preview what would be updated (plan mode - default, safe)
./update-prs-to-new-branches.sh --plan

# Actually update the PRs (apply mode - makes changes)
./update-prs-to-new-branches.sh --apply

# Update PRs for multiple repositories
./update-prs-to-new-branches.sh --apply repos.txt

# Update PRs for a specific repository
./update-prs-to-new-branches.sh --apply /path/to/repository
```

**Important**: The script defaults to `--plan` mode (preview only). You must use `--apply` to actually update PRs.

### Branch Mappings

- `stage-env-copy` → `sandbox`
- `stage-env` → `qa`
- `main` → `main` (no change)

The script only updates **open** pull requests. Closed or merged PRs are not modified.

## Setting Up Branch Protection

After migration, use the `setup-branch-protection.sh` script to configure branch protection rules:

### Prerequisites

- GitHub CLI (`gh`) must be installed: https://cli.github.com/
- Authenticated with GitHub: `gh auth login`
- Repository admin permissions (required for setting branch protection)

### Usage

```bash
# Preview what would be configured (plan mode - default)
./setup-branch-protection.sh --plan

# Actually configure branch protection (apply mode)
./setup-branch-protection.sh --apply

# Configure protection for multiple repositories
./setup-branch-protection.sh --apply repos.txt

# Configure protection for a specific repository
./setup-branch-protection.sh --apply /path/to/repository
```

### Protection Rules Configured

- **`main`** (Production):
  - Require pull requests before merging
  - Require CODEOWNERS approval
  - Require CI workflows to pass
  - Prevent force pushes
  - Prevent branch deletion
  - Require up-to-date branch before merge

- **`pre-prod`** (Release Freeze):
  - Require pull requests
  - Require CODEOWNERS approval
  - CI checks mandatory
  - No direct pushes
  - No force pushes

- **`qa`** (QA Testing):
  - Require pull requests
  - Require CI checks
  - Require review from QA/codeowners
  - No force pushes
  - Allowed to be deleted and recreated

- **`sandbox`** (Dev-Only):
  - Allow direct pushes
  - Pull requests optional
  - No codeowners required
  - CI optional
  - Allow force pushes

- **`stage-env-copy`, `stage-env`** (Deprecated):
  - Set to read-only (locked)
  - Prevents new commits

**Note**: The script defaults to `--plan` mode for safety. Use `--apply` to actually configure protection rules.

**Important**: You may need to manually configure CI status check contexts in the repository settings after running the script, as the script cannot determine which specific CI checks your repository uses.

## Troubleshooting

- **"Not a git repository"**: Make sure you're in a git repository directory
- **"Failed to push"**: Check your git credentials and remote permissions
- **Branch already exists**: The script will skip creation if branch exists (won't overwrite)
- **"GitHub CLI not installed"**: Install `gh` from https://cli.github.com/ and run `gh auth login`
- **"GitHub CLI not authenticated"**: Run `gh auth login` to authenticate

