#!/bin/bash

# Script to migrate repositories from old branching strategy to new one
# Old: stage-env-copy -> stage-env -> main
# New: sandbox (copy of stage-env-copy) -> qa (from stage-env) -> pre-prod (from qa) -> main
# Feature branches are checked out from pre-prod
# Migration order: 1) Create qa from stage-env, 2) Create pre-prod from qa, 3) Create sandbox from stage-env-copy
# Note: stage-env-copy is preserved (not renamed) to avoid breaking existing workflows

set -e  

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' 

print_info() {
    echo -e "${BLUE}[INFO]${NC} $1"
}

print_success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1"
}

print_warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

check_git_repo() {
    if ! git rev-parse --git-dir > /dev/null 2>&1; then
        print_error "Not a git repository. Exiting."
        exit 1
    fi
}

branch_exists() {
    git show-ref --verify --quiet refs/heads/"$1" || \
    git show-ref --verify --quiet refs/remotes/origin/"$1"
}

get_current_branch() {
    git rev-parse --abbrev-ref HEAD
}

create_branch_from() {
    local source_branch=$1
    local target_branch=$2
    
    if branch_exists "$target_branch"; then
        print_warning "Branch '$target_branch' already exists. Skipping creation."
        return 0
    fi
    
    if git show-ref --verify --quiet refs/heads/"$source_branch"; then
        print_info "Creating '$target_branch' from local '$source_branch'"
        git checkout -b "$target_branch" "$source_branch"
    elif git show-ref --verify --quiet refs/remotes/origin/"$source_branch"; then
        print_info "Creating '$target_branch' from remote '$source_branch'"
        git checkout -b "$target_branch" "origin/$source_branch"
    else
        print_error "Source branch '$source_branch' does not exist locally or remotely."
        return 1
    fi
}

migrate_repo() {
    local repo_path=$1
    
    print_info "=========================================="
    print_info "Migrating repository: $repo_path"
    print_info "=========================================="
    
    cd "$repo_path" || {
        print_error "Failed to change to directory: $repo_path"
        return 1
    }
    
    check_git_repo
    
    print_info "Fetching latest changes from remote..."
    git fetch origin || {
        print_warning "Failed to fetch from origin. Continuing with local branches..."
    }
    
    local current_branch=$(get_current_branch)
    print_info "Current branch: $current_branch"
    
    print_info "Step 1: Creating 'qa' branch from 'stage-env'..."
    if branch_exists "stage-env"; then
        create_branch_from "stage-env" "qa"
        print_success "Created 'qa' branch from 'stage-env'"
    else
        print_error "Branch 'stage-env' does not exist. Cannot create 'qa'."
        return 1
    fi
    
    print_info "Step 2: Creating 'pre-prod' branch from 'qa'..."
    create_branch_from "qa" "pre-prod"
    print_success "Created 'pre-prod' branch from 'qa'"
    
    print_info "Step 3: Creating 'sandbox' branch from 'stage-env-copy'..."
    if branch_exists "stage-env-copy"; then
        create_branch_from "stage-env-copy" "sandbox"
        print_success "Created 'sandbox' branch from 'stage-env-copy' (existing branch preserved)"
    else
        print_warning "Branch 'stage-env-copy' does not exist. Creating 'sandbox' from 'qa' instead."
        create_branch_from "qa" "sandbox"
        print_success "Created 'sandbox' branch from 'qa'"
    fi
    
    print_info "Step 4: Pushing branches to remote..."
    if branch_exists "sandbox"; then
        git push -u origin sandbox 2>/dev/null || print_warning "Failed to push 'sandbox' branch (may already exist)"
    fi
    git push -u origin qa || print_warning "Failed to push 'qa' branch"
    git push -u origin pre-prod || print_warning "Failed to push 'pre-prod' branch"
    
    git checkout "$current_branch" > /dev/null 2>&1
    
    print_success "Migration completed for: $repo_path"
    print_info ""
}

resolve_path() {
    local path=$1
    local base_dir=$2
    
    if [[ "$path" = /* ]]; then
        echo "$path"
    else
        echo "$(cd "$base_dir" && cd "$path" && pwd)" 2>/dev/null || echo "$path"
    fi
}

migrate_multiple_repos() {
    local repos_file=$1
    
    if [ ! -f "$repos_file" ]; then
        print_error "Repos file '$repos_file' does not exist."
        exit 1
    fi
    
    local repos_file_dir=$(cd "$(dirname "$repos_file")" && pwd)
    
    print_info "Reading repositories from: $repos_file"
    
    while IFS= read -r repo_path || [ -n "$repo_path" ]; do
        [[ -z "$repo_path" || "$repo_path" =~ ^[[:space:]]*# ]] && continue
        
        repo_path=$(echo "$repo_path" | xargs)
        
        local resolved_path=$(resolve_path "$repo_path" "$repos_file_dir")
        
        if [ -d "$resolved_path" ]; then
            migrate_repo "$resolved_path"
        else
            print_warning "Repository path does not exist: $repo_path (resolved: $resolved_path)"
        fi
    done < "$repos_file"
}

main() {
    print_info "Branching Strategy Migration Script"
    print_info "===================================="
    print_info ""
    print_info "Old Strategy: stage-env-copy -> stage-env -> main"
    print_info "New Strategy: sandbox (copy) -> qa -> pre-prod -> main"
    print_info "Migration: 1) Create qa from stage-env, 2) Create pre-prod from qa, 3) Create sandbox from stage-env-copy"
    print_info "Note: stage-env-copy is preserved (not renamed) to avoid breaking existing workflows"
    print_info "Feature branches should be checked out from pre-prod"
    print_info ""
    
    if [ -n "$1" ]; then
        local repos_file=$1
        if [[ "$repos_file" != /* ]]; then
            repos_file="$(cd "$(dirname "$repos_file")" && pwd)/$(basename "$repos_file")"
        fi
        migrate_multiple_repos "$repos_file"
    else
        local current_dir=$(pwd)
        migrate_repo "$current_dir"
    fi
    
    print_success "=========================================="
    print_success "Migration process completed!"
    print_success "=========================================="
    print_info ""
    print_info "Next steps:"
    print_info "1. Update CI/CD pipelines to use new branch names"
    print_info "2. Update branch protection rules"
    print_info "3. Inform team members about the new branching strategy"
    print_info "4. Feature branches should be checked out from 'pre-prod'"
    print_info ""
}

main "$@"
