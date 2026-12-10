#!/bin/bash
set -Eeuo pipefail
IFS=$'\n\t'

# ============================================================
# CONFIGURATION
# ============================================================

PROJECT_FOLDER="copy-metadata-carryover"
REPOSITORY_NAME="copy-metadata-carryover"
GITHUB_USERNAME="satishkumarai"
VISIBILITY="private"
DEFAULT_BRANCH="main"
COMMIT_MESSAGE="feat: initial project deployment"

REPOSITORY_DESCRIPTION="Snowflake metadata carryover implementation with an interactive Quickstart guide."

PROJECT_PATH="$HOME/Desktop/$PROJECT_FOLDER"
REPOSITORY_URL="https://github.com/$GITHUB_USERNAME/$REPOSITORY_NAME.git"
REPOSITORY_WEB_URL="https://github.com/$GITHUB_USERNAME/$REPOSITORY_NAME"

COMMIT_STATUS="No changes"
PUSH_STATUS="Not attempted"

die() {
    echo "ERROR: $*" >&2
    exit 1
}

confirm() {
    local answer
    read -r -p "$1 [y/N]: " answer
    [[ "$answer" =~ ^([yY]|[yY][eE][sS])$ ]]
}

# ============================================================
# VALIDATION
# ============================================================

[[ -d "$PROJECT_PATH" ]] || die "Project folder not found: $PROJECT_PATH"
[[ -w "$PROJECT_PATH" ]] || die "Project folder is not writable."
[[ "$VISIBILITY" == "private" || "$VISIBILITY" == "public" ]] || die "Invalid visibility."
git check-ref-format --branch "$DEFAULT_BRANCH" >/dev/null || die "Invalid branch."

command -v git >/dev/null || die "Install Git: brew install git"
command -v gh >/dev/null || die "Install GitHub CLI: brew install gh"

gh auth status >/dev/null 2>&1 || die "Run gh auth login first."

AUTH_USER="$(gh api user --jq '.login')"
[[ "$AUTH_USER" == "$GITHUB_USERNAME" ]] || die "Authenticated account mismatch: $AUTH_USER"

cd "$PROJECT_PATH"

# ============================================================
# GIT INITIALIZATION
# ============================================================

if [[ ! -d .git ]]; then
    git init
fi

[[ "$(git rev-parse --show-toplevel)" == "$PROJECT_PATH" ]] ||
    die "Unexpected Git repository root."

CURRENT_BRANCH="$(git branch --show-current)"

if [[ "$CURRENT_BRANCH" != "$DEFAULT_BRANCH" ]]; then
    if git show-ref --verify --quiet "refs/heads/$DEFAULT_BRANCH"; then
        [[ -n "$CURRENT_BRANCH" ]] || git switch "$DEFAULT_BRANCH"
        [[ -z "$CURRENT_BRANCH" ]] || git switch "$DEFAULT_BRANCH"
    elif [[ -n "$CURRENT_BRANCH" ]]; then
        git branch -M "$DEFAULT_BRANCH"
    else
        git symbolic-ref HEAD "refs/heads/$DEFAULT_BRANCH"
    fi
fi

# ============================================================
# GITIGNORE
# ============================================================

touch .gitignore

IGNORE_ENTRIES=(
    ".DS_Store"
    ".env"
    ".env.*"
    "*.pem"
    "*.key"
    "*.p8"
    "*.p12"
    "*.jks"
    "*.keystore"
    "node_modules/"
    "venv/"
    ".venv/"
    "__pycache__/"
    ".terraform/"
    "terraform.tfstate*"
    ".aws/"
    ".azure/"
    ".ssh/"
    "credentials/"
    "secrets/"
    "*.log"
)

for entry in "${IGNORE_ENTRIES[@]}"; do
    grep -Fxq "$entry" .gitignore || printf '%s\n' "$entry" >> .gitignore
done

# ============================================================
# SENSITIVE FILE DETECTION
# ============================================================

echo "Scanning project for sensitive filenames..."

SUSPICIOUS=0

while IFS= read -r -d '' file; do
    name="$(basename "$file")"

    case "$name" in
        .env|.env.*|*.pem|*.key|*.p8|*.p12|*.pfx|*.jks|*.keystore|\
        id_rsa|id_ed25519|id_ecdsa|credentials.json|\
        service-account.json|secrets.json|*.tfstate)
            echo "SUSPICIOUS: $file"
            SUSPICIOUS=1
            ;;
    esac

    case "$file" in
        */.aws/*|*/.azure/*|*/.ssh/*|*/credentials/*|*/secrets/*)
            echo "SENSITIVE DIRECTORY: $file"
            SUSPICIOUS=1
            ;;
    esac
done < <(
    find . \
        -path './.git' -prune -o \
        -path './node_modules' -prune -o \
        -path './.venv' -prune -o \
        -path './venv' -prune -o \
        -type f -print0
)

if [[ "$SUSPICIOUS" -eq 1 ]]; then
    confirm "Potentially sensitive files found. Continue to staged checks?" ||
        die "Deployment cancelled."
fi

# ============================================================
# STAGING
# ============================================================

git add -A

echo
echo "STAGED CHANGES"
git status
git diff --cached --stat
git diff --cached --check || die "Staged patch validation failed."

# ============================================================
# STAGED CONTENT SECURITY CHECK
# ============================================================

PATTERNS=(
    '-----BEGIN (RSA |EC |OPENSSH |DSA )?PRIVATE KEY-----'
    'AKIA[0-9A-Z]{16}'
    'ASIA[0-9A-Z]{16}'
    'gh[pousr]_[A-Za-z0-9_]{20,}'
    'github_pat_[A-Za-z0-9_]{20,}'
    'xox[baprs]-[A-Za-z0-9-]{10,}'
    '-----BEGIN CERTIFICATE-----'
    'secret_access_key[[:space:]]*='
    'client_secret[[:space:]]*='
    'api_key[[:space:]]*='
)

while IFS= read -r -d '' file; do
    name="$(basename "$file")"

    case "$name" in
        .env|.env.*|*.pem|*.key|*.p8|*.p12|*.pfx|*.jks|*.keystore|\
        id_rsa|id_ed25519|id_ecdsa|credentials.json|\
        service-account.json|secrets.json|*.tfstate)
            die "Sensitive file is staged: $file"
            ;;
    esac

    for pattern in "${PATTERNS[@]}"; do
        if git show ":$file" 2>/dev/null | grep -I -E -q "$pattern"; then
            die "Potential secret detected in staged file: $file"
        fi
    done
done < <(git diff --cached --name-only -z)

echo "Staged content security checks passed."

# ============================================================
# COMMIT
# ============================================================

git status

if ! git diff --cached --quiet; then
    confirm "Approve staged changes and commit?" || die "Commit cancelled."
    git commit -m "$COMMIT_MESSAGE"
    COMMIT_STATUS="Created"
else
    echo "No changes to commit."
fi

git rev-parse --verify HEAD >/dev/null 2>&1 ||
    die "No local commit exists."

# ============================================================
# GITHUB REPOSITORY
# ============================================================

if gh repo view "$GITHUB_USERNAME/$REPOSITORY_NAME" >/dev/null 2>&1; then
    echo "Existing repository found. Reusing it."
else
    echo "Creating GitHub repository..."

    if [[ "$VISIBILITY" == "private" ]]; then
        VISIBILITY_FLAG="--private"
    else
        VISIBILITY_FLAG="--public"
    fi

    gh repo create "$GITHUB_USERNAME/$REPOSITORY_NAME" \
        "$VISIBILITY_FLAG" \
        --description "$REPOSITORY_DESCRIPTION"
fi

ACTUAL_OWNER="$(gh repo view "$GITHUB_USERNAME/$REPOSITORY_NAME" \
    --json nameWithOwner --jq '.nameWithOwner')"

[[ "$ACTUAL_OWNER" == "$GITHUB_USERNAME/$REPOSITORY_NAME" ]] ||
    die "Repository ownership mismatch."

ACTUAL_VISIBILITY="$(gh repo view "$GITHUB_USERNAME/$REPOSITORY_NAME" \
    --json isPrivate --jq '.isPrivate')"

if [[ "$VISIBILITY" == "private" ]]; then
    [[ "$ACTUAL_VISIBILITY" == "true" ]] ||
        die "Existing repository is public. No visibility changes made."
else
    [[ "$ACTUAL_VISIBILITY" == "false" ]] ||
        die "Existing repository is private. No visibility changes made."
fi

# ============================================================
# REMOTE MANAGEMENT
# ============================================================

if git remote get-url origin >/dev/null 2>&1; then
    EXISTING_REMOTE="$(git remote get-url origin)"

    echo "Existing origin: $EXISTING_REMOTE"
    echo "Expected origin: $REPOSITORY_URL"

    if [[ "$EXISTING_REMOTE" != "$REPOSITORY_URL" ]]; then
        confirm "Change origin URL?" || die "Remote unchanged."
        git remote set-url origin "$REPOSITORY_URL"
    fi
else
    git remote add origin "$REPOSITORY_URL"
fi

[[ "$(git remote get-url origin)" == "$REPOSITORY_URL" ]] ||
    die "Remote verification failed."

# ============================================================
# FETCH AND HISTORY PROTECTION
# ============================================================

git fetch origin || die "Remote fetch failed."

REMOTE_REFS="$(git ls-remote --heads origin)" ||
    die "Unable to inspect remote branches."

REMOTE_BRANCH="refs/remotes/origin/$DEFAULT_BRANCH"

if git show-ref --verify --quiet "$REMOTE_BRANCH"; then

    REMOTE_SHA="$(git rev-parse "$REMOTE_BRANCH")"
    LOCAL_SHA="$(git rev-parse HEAD)"

    if git merge-base --is-ancestor "$REMOTE_SHA" "$LOCAL_SHA"; then
        echo "Fast-forward push is safe."
    elif git merge-base --is-ancestor "$LOCAL_SHA" "$REMOTE_SHA"; then
        die "Remote contains commits missing locally. Reconcile manually."
    else
        die "Divergent or unrelated history. Reconcile manually."
    fi

elif [[ -n "$REMOTE_REFS" ]]; then
    die "Remote contains other branches. Manual history review required."
fi

# ============================================================
# SAFE PUSH
# ============================================================

git push -u origin "$DEFAULT_BRANCH" ||
    die "Push failed. No force push attempted."

PUSH_STATUS="Verified push"

# ============================================================
# DEFAULT BRANCH
# ============================================================

gh api --method PATCH \
    "repos/$GITHUB_USERNAME/$REPOSITORY_NAME" \
    -f "default_branch=$DEFAULT_BRANCH" >/dev/null ||
    die "Unable to set GitHub default branch."

# ============================================================
# FINAL VERIFICATION
# ============================================================

REMOTE_SHA="$(git ls-remote origin "refs/heads/$DEFAULT_BRANCH" | awk 'NR==1 {print $1}')"
LOCAL_SHA="$(git rev-parse HEAD)"

[[ -n "$REMOTE_SHA" && "$REMOTE_SHA" == "$LOCAL_SHA" ]] ||
    die "Local and remote commits do not match."

GITHUB_DEFAULT="$(gh repo view "$GITHUB_USERNAME/$REPOSITORY_NAME" \
    --json defaultBranchRef --jq '.defaultBranchRef.name')"

[[ "$GITHUB_DEFAULT" == "$DEFAULT_BRANCH" ]] ||
    die "GitHub default branch verification failed."

[[ "$(git remote get-url origin)" == "$REPOSITORY_URL" ]] ||
    die "Remote URL verification failed."

[[ -z "$(git status --porcelain)" ]] ||
    die "Working tree is not clean after deployment."

# ============================================================
# DEPLOYMENT SUMMARY
# ============================================================

echo
echo "============================================================"
echo "             GITHUB DEPLOYMENT SUMMARY"
echo "============================================================"
printf "%-25s : %s\n" "Project Folder" "$PROJECT_PATH"
printf "%-25s : %s\n" "Repository Name" "$REPOSITORY_NAME"
printf "%-25s : %s\n" "GitHub Username" "$GITHUB_USERNAME"
printf "%-25s : %s\n" "Visibility" "$VISIBILITY"
printf "%-25s : %s\n" "Local Branch" "$DEFAULT_BRANCH"
printf "%-25s : %s\n" "Remote URL" "$REPOSITORY_URL"
printf "%-25s : %s\n" "Repository URL" "$REPOSITORY_WEB_URL"
printf "%-25s : %s\n" "Commit Status" "$COMMIT_STATUS"
printf "%-25s : %s\n" "Push Status" "$PUSH_STATUS"
printf "%-25s : %s\n" "Default Branch" "$GITHUB_DEFAULT"
printf "%-25s : %s\n" "Deployment Status" "SUCCESS"
echo "============================================================"
echo "GitHub: $REPOSITORY_WEB_URL"
