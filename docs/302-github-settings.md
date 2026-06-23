# 302 — GitHub Settings: Repository Configuration as Code

This document explains the settings-as-code model, what each settings file
controls, how the `apply-settings.yml` workflow applies them, and the exact
steps to make a settings change.

The only GitHub UI steps required are covered in the
[Initial setup](#initial-setup-ui-steps-required-once) section below. All
subsequent settings changes are made by editing JSON files and pushing to
`main`.

## Settings-as-Code Model

Repository settings are stored as JSON files under `.github/settings/` and
applied automatically by the `apply-settings.yml` GitHub Actions workflow
whenever those files change on `main`. This means:

- Settings are version-controlled alongside code
- All changes go through a pull request and CI review
- No manual GitHub UI interaction is required after initial setup
- The repository state on GitHub always reflects what is in the repository files

## Settings Files

### `.github/settings/repository.json`

Controls repository-level merge and branch behaviour:

```json
{
  "allow_merge_commit": false,
  "allow_squash_merge": false,
  "allow_rebase_merge": true,
  "delete_branch_on_merge": true
}
```

- **Rebase-only merges:** Enforces a linear history on `main`.
- **Delete branch on merge:** Feature branches are deleted automatically after
  merging, keeping the repository tidy.

### `.github/settings/rulesets.json`

Defines two branch/tag rulesets:

**`main` branch ruleset:**

| Rule                              | Value                                                                                        |
| --------------------------------- | -------------------------------------------------------------------------------------------- |
| Deletion protection               | enabled                                                                                      |
| Non-fast-forward prevention       | enabled (no force-push)                                                                      |
| Required linear history           | enabled                                                                                      |
| Required pull request reviews     | 1 approval required                                                                          |
| Dismiss stale reviews on push     | enabled                                                                                      |
| Required review thread resolution | enabled                                                                                      |
| Required status checks            | `CI / quality`, `Security / audit`, `Security / License check`, `Security / Secret scanning` |
| Strict status check policy        | enabled (branch must be up to date before merging)                                           |
| Bypass actors                     | GitHub Actions app (actor ID `41898282`) — allows automated releases                         |

**`release-tags` tag ruleset:**

| Rule                        | Value   |
| --------------------------- | ------- |
| Deletion protection         | enabled |
| Non-fast-forward prevention | enabled |

### `.github/settings/labels.json`

Defines the full set of issue and pull request labels as a JSON array. Each
label has `name`, `color`, and `description` fields. Edit this file to add,
rename, or recolour labels — the workflow creates or updates labels on push.

### `.github/settings/variables.json`

Defines GitHub Actions repository-level variables as a JSON array. Each entry
has `name` and `value` fields. Variables defined here are synced by the workflow
on push.

## `apply-settings.yml` Workflow

**Trigger conditions:**

- Push to `main` that touches `.github/settings/**` or
  `.github/workflows/apply-settings.yml`
- Manual trigger via `workflow_dispatch`

**Authentication:**

The workflow runs in the `repository-settings` GitHub environment and uses
`GH_TOKEN: ${{ secrets.SETTINGS_PAT }}`. This fine-grained PAT must have
repository admin permissions (see
[Initial setup](#initial-setup-ui-steps-required-once) below).

**What the workflow applies:**

1. `PATCH repos/<owner>/<repo>` with `repository.json` (merge strategy, delete
   on merge)
2. Creates or updates each label from `labels.json` using `gh api`
3. Creates or updates each repository variable from `variables.json`
4. Creates or updates each ruleset from `rulesets.json`

The workflow uses `gh api` directly — no third-party actions are involved.

## Initial Setup (UI Steps Required Once)

These two steps require the GitHub UI. They are performed once, before the first
push to `main`.

### Step 1: Create the `SETTINGS_PAT` fine-grained personal access token

1. Go to **GitHub -> Settings -> Developer settings -> Personal access tokens ->
   Fine-grained tokens**
2. Click **Generate new token**
3. Set the token name to `SETTINGS_PAT` (or any descriptive name)
4. Set the resource owner to the organisation or personal account that owns the
   repository
5. Set **Repository access** to **Only select repositories** and select your
   repository
6. Under **Repository permissions**, grant:
   - **Administration:** Read and write (required to PATCH repository settings
     and manage rulesets)
   - **Contents:** Read-only (required for checkout)
   - **Metadata:** Read-only (granted automatically)
7. Click **Generate token** and copy the value — you will not see it again

### Step 2: Create the `repository-settings` environment and add the secret

1. Go to your repository on GitHub -> **Settings -> Environments**
2. Click **New environment**, name it `repository-settings`, click **Configure
   environment**
3. Under **Environment secrets**, click **Add secret**
4. Name: `SETTINGS_PAT`, Value: the token you generated in Step 1
5. Click **Add secret**

No protection rules are required on this environment. Once saved, the
`apply-settings.yml` workflow can authenticate.

## Making a Settings Change

After initial setup, all changes follow this workflow:

```bash
# 1. Create a branch
git checkout -b chore/update-settings

# 2. Edit the relevant settings file
# e.g. add a new label to .github/settings/labels.json

# 3. Commit and push
git add .github/settings/
git commit -m "chore: add 'needs-triage' label"
git push origin chore/update-settings

# 4. Open a pull request on GitHub
# CI runs — the settings change is reviewed like any other code change

# 5. Merge to main
# apply-settings.yml triggers automatically and applies the change
```

There is no manual "apply" step. Once the PR merges to `main`, the workflow runs
and the repository settings on GitHub are updated within seconds.

## Verifying Applied Settings

After `apply-settings.yml` runs, verify in the GitHub UI:

- **Repository settings** -> Confirm merge strategy matches `repository.json`
- **Labels** -> Confirm labels match `labels.json`
- **Rules** -> `Settings -> Rules -> Rulesets` -> Confirm rulesets match
  `rulesets.json`

The workflow logs show `Updating` or `Creating` for each resource — check
**Actions -> Apply repository settings** for the run details.
