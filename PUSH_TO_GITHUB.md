# How to Push Code to GitHub

This guide will help you push your dbt-medallion-postgres project to GitHub.

## Prerequisites

- Git installed on your system
- GitHub account created
- GitHub repository created (or ready to create one)

## Step 1: Initialize Git Repository (if not already done)

```bash
cd /Users/amnamunawar/dbt-medallion-postgres

# Check if git is already initialized
git status

# If not initialized, run:
git init
```

## Step 2: Configure Git (First Time Only)

```bash
# Set your name and email
git config --global user.name "Your Name"
git config --global user.email "your.email@example.com"
```

## Step 3: Create a GitHub Repository

1. Go to https://github.com
2. Click the "+" icon in the top right
3. Select "New repository"
4. Enter repository name: `dbt-medallion-postgres`
5. Choose visibility: Public or Private
6. **DO NOT** initialize with README (we already have one)
7. Click "Create repository"

## Step 4: Stage and Commit Your Files

```bash
# Check what files will be committed
git status

# Add all files (respects .gitignore)
git add .

# Check what's staged
git status

# Commit with a meaningful message
git commit -m "Initial commit: dbt medallion architecture with TimescaleDB support"
```

## Step 5: Connect to GitHub and Push

Replace `YOUR_USERNAME` with your actual GitHub username:

```bash
# Add remote repository
git remote add origin https://github.com/YOUR_USERNAME/dbt-medallion-postgres.git

# Verify remote is added
git remote -v

# Push to GitHub (main branch)
git push -u origin main

# If your default branch is master, use:
# git push -u origin master
```

## Step 6: Verify Upload

1. Go to your GitHub repository URL
2. Refresh the page
3. Confirm all files are visible

## Common Issues and Solutions

### Issue: Branch name mismatch
```bash
# Check current branch name
git branch

# Rename branch from master to main (if needed)
git branch -M main

# Then push again
git push -u origin main
```

### Issue: Authentication required
```bash
# For HTTPS, you'll need a Personal Access Token (PAT)
# Go to GitHub Settings → Developer Settings → Personal Access Tokens
# Generate a token with 'repo' permissions
# Use the token as your password when pushing
```

### Issue: Repository already exists on GitHub
```bash
# Pull first to merge
git pull origin main --allow-unrelated-histories

# Then push
git push -u origin main
```

## Making Future Updates

After the initial push, updating code is simple:

```bash
# 1. Check what changed
git status

# 2. Add changed files
git add .

# 3. Commit with descriptive message
git commit -m "Description of changes"

# 4. Push to GitHub
git push
```

## Branching Strategy (Recommended)

For team collaboration:

```bash
# Create a new branch for features
git checkout -b feature/new-feature

# Make changes and commit
git add .
git commit -m "Add new feature"

# Push branch to GitHub
git push -u origin feature/new-feature

# Create Pull Request on GitHub for review
```

## Files That Will NOT Be Pushed

The following are excluded via `.gitignore`:

- `target/` - dbt compiled files
- `dbt_packages/` - dbt dependencies
- `logs/` - log files
- `venv/` - Python virtual environment
- `__pycache__/` - Python cache
- `.env` - environment variables
- `profiles.yml` - actual credentials (template is tracked)

## Quick Command Reference

```bash
# Check repository status
git status

# View commit history
git log --oneline

# See what changed
git diff

# Undo staged changes
git reset HEAD <file>

# Create new branch
git checkout -b branch-name

# Switch branches
git checkout branch-name

# Pull latest changes
git pull origin main

# Force push (use with caution!)
# git push --force origin main
```

## Next Steps After Push

1. Add repository description on GitHub
2. Add topics/tags for discoverability
3. Enable branch protection rules (Settings → Branches)
4. Set up GitHub Actions for CI/CD (already configured in `.github/workflows/`)
5. Add collaborators (Settings → Collaborators)

## Security Note

Make sure to:
- Never commit actual credentials
- Use environment variables for sensitive data
- Review `.gitignore` before first push
- Enable two-factor authentication on GitHub
- Use SSH keys or Personal Access Tokens for authentication

