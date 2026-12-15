#!/usr/bin/env bash
# Decides which dependency bot PRs can merge without a review, and merges them.
#
#   deps-bot.sh guard <pr>   The "guard" check (deps-bot-guard-workflow.yaml): passes for
#                            PRs not opened by a dependency bot (the usual review applies),
#                            for bot PRs that are safe to merge without a review, and for
#                            bot PRs approved at their latest commit. Fails otherwise.
#   deps-bot.sh merge        Merges every open bot PR that is safe to merge without a
#                            review and whose checks all passed (deps-bot-merge-workflow.yaml).
#   deps-bot.sh rerun-guard <pr>
#                            Re-runs a failed guard check, after the PR was approved.
#
# A bot PR is safe to merge without a review when:
# - it was opened by one of DEPS_BOT_LOGINS, from a branch of this repo starting with one
#   of DEPS_BOT_BRANCH_PREFIXES (package updates, never GitHub Actions);
# - every commit was created by GitHub for that bot: authored by the bot, committed by
#   GitHub (web-flow) and verified. Author names alone prove nothing, anyone can write them;
# - it only changes files matching DEPS_BOT_ALLOWED_FILES, and only version numbers in the
#   Gemfile and gemspec, with no new gem sources in Gemfile.lock;
# - no gem gets a major update or a downgrade, judged by comparing the old and new versions
#   in the diff of the Gemfile, the gemspec and Gemfile.lock, so that a gem the lockfile
#   pulls along counts too. 0.x versions count a minor change as major, as semver does.
#   Versions that can't be compared need a review;
# - Dependabot's commit message lists its updates, none of them a major one.
#
# Known limits:
# - Gemfile.lock may gain new gems, e.g. new dependencies of an updated gem, as Dependabot
#   adds them legitimately. Only new gem sources are refused; the dependency-review check
#   fails versions with known vulnerabilities.
# - Who pushed to the PR's branch isn't checked, only who created its commits. Re-pushed
#   older bot commits are mostly caught as downgrades, or as behind main when merging.
#
# Required checks only count when GitHub Actions ran them, so a check of the same name from
# another app can't stand in for them.
#
# Needs GH_TOKEN (read access to the repo's pull requests, checks and contents; merging and
# commenting need write access) and GITHUB_REPOSITORY. Merges only when DEPS_BOT_DRY_RUN is
# false. Uses the jq built into the gh CLI, so it needs nothing else.
set -o errexit -o nounset -o pipefail

REPO="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY must be set}"
BOT_LOGINS="${DEPS_BOT_LOGINS:-dependabot[bot]}"
BRANCH_PREFIXES="${DEPS_BOT_BRANCH_PREFIXES:-dependabot/bundler/}"
ALLOWED_FILES="${DEPS_BOT_ALLOWED_FILES:-^(Gemfile|Gemfile\.lock|[^/]+\.gemspec)$}"
REQUIRED_CHECKS="${DEPS_BOT_REQUIRED_CHECKS:-build guard dependency-review}"
DRY_RUN="${DEPS_BOT_DRY_RUN:-true}"
GUARD_WORKFLOW="deps-bot-guard-workflow.yaml"

log() { printf '%s\n' "$*" >&2; }

summary() {
  log "$*"
  if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then printf '%s\n' "$*" >> "$GITHUB_STEP_SUMMARY"; fi
}

is_bot() {
  local login=$1 bot
  for bot in $BOT_LOGINS; do [[ "$login" == "$bot" ]] && return 0; done
  return 1
}

has_allowed_prefix() {
  local branch=$1 prefix
  for prefix in $BRANCH_PREFIXES; do [[ "$branch" == "$prefix"* ]] && return 0; done
  return 1
}

# Replaces the quoted version numbers on Gemfile and gemspec lines with V, keeping the
# operators, so that two lines only differing in versions compare equal
normalise_versions() {
  sed -E "s/(['\"])([~><=!]+ *)?[0-9]+(\.[0-9A-Za-z]+)*(['\"])/\1\2V\4/g"
}

# Reads a diff on stdin and prints "<gem> <version>" for each version on its lines starting
# with $2 ("-" for old, "+" for new) in file $1. In the Gemfile and gemspec, a gem with
# several requirements gets one entry per requirement (<gem>#1, <gem>#2, ...). In
# Gemfile.lock, only the resolved versions count ("    rexml (3.4.4)"), with the platform
# kept in the name, e.g. nokogiri-x86_64-linux
gem_versions() {
  local file=$1 sign=$2 name rest version index
  if [[ "$file" == "Gemfile.lock" ]]; then
    { grep -E "^[$sign]" || true; } | cut -c2- |
      sed -nE 's/^    ([A-Za-z0-9_.-]+) \(([0-9][^)]*)\)$/\1 \2/p' |
      awk '{ base = $2; sub(/-.*/, "", base); print $1 substr($2, length(base) + 1), base }'
  else
    { grep -E "^[$sign]" || true; } | cut -c2- |
      sed -nE "s/^ *(gem|[a-z]+\.add_[a-z_]*dependency) ['\"]([^'\"]+)['\"](.*)$/\2 \3/p" |
      while read -r name rest; do
        index=0
        for version in $(grep -oE "['\"][~><=! ]*[0-9][0-9A-Za-z.]*['\"]" <<< "$rest" | tr -d "'\"~><=! "); do
          index=$((index + 1))
          echo "$name#$index $version"
        done
      done
  fi
}

# Reads "<gem> <old> <new>" lines and prints the major updates and downgrades among them
version_changes_needing_review() {
  local name old new old_major old_minor new_major new_minor lower
  while read -r name old new; do
    [[ "$old" != "$new" ]] || continue
    name=${name%#*}
    IFS=. read -r old_major old_minor _ <<< "$old"
    IFS=. read -r new_major new_minor _ <<< "$new"
    if ! [[ "$old_major" =~ ^[0-9]+$ && "$new_major" =~ ^[0-9]+$ ]]; then
      echo "can't compare the versions of $name ($old, $new)"
      continue
    fi
    lower=$(printf '%s\n%s\n' "$old" "$new" | sort -V | head -n 1)
    if [[ "$lower" == "$new" ]]; then
      echo "downgrades $name from $old to $new"
    elif [[ "$old_major" != "$new_major" ]] ||
         [[ "$old_major" == "0" && "${old_minor:-0}" != "${new_minor:-0}" ]]; then
      echo "major update of $name from $old to $new"
    fi
  done
}

# Prints the reasons a bot PR isn't safe to merge without a review; prints nothing if it is
reasons_not_safe() {
  local pr=$1 author branch head_repo head_sha state draft
  IFS=$'\t' read -r author branch head_repo head_sha state draft < <(
    gh api "repos/$REPO/pulls/$pr" \
      --jq '[.user.login, .head.ref, (.head.repo.full_name // "-"), .head.sha, .state, .draft] | @tsv')

  is_bot "$author" || echo "opened by $author, not by a dependency bot"
  [[ "$head_repo" == "$REPO" ]] || echo "branch isn't in $REPO"
  has_allowed_prefix "$branch" || echo "branch $branch isn't a package update branch ($BRANCH_PREFIXES)"
  [[ "$state" == "open" ]] || echo "PR is $state"
  [[ "$draft" == "false" ]] || echo "PR is a draft"

  local sha commit_author committer verified last_sha="" count=0
  while IFS=$'\t' read -r sha commit_author committer verified; do
    count=$((count + 1))
    last_sha=$sha
    [[ "$commit_author" == "$author" ]] || echo "commit ${sha:0:7} is authored by $commit_author"
    [[ "$committer" == "web-flow" ]] || echo "commit ${sha:0:7} wasn't created by GitHub"
    [[ "$verified" == "true" ]] || echo "commit ${sha:0:7} isn't verified"
  done < <(gh api --paginate "repos/$REPO/pulls/$pr/commits" \
    --jq '.[] | [.sha, (.author.login // "-"), (.committer.login // "-"), .commit.verification.verified] | @tsv')
  [[ "$count" -gt 0 ]] || echo "PR has no commits"
  [[ "$last_sha" == "$head_sha" ]] || echo "commit list doesn't end at the PR's head commit"

  local update_types
  update_types=$(gh api --paginate "repos/$REPO/pulls/$pr/commits" --jq '.[].commit.message' |
    grep -oE 'update-type: version-update:semver-[a-z]+' | sed 's/.*semver-//' | sort -u || true)
  [[ -n "$update_types" ]] || echo "commit message doesn't list the update types"
  if grep -qx 'major' <<< "$update_types"; then echo "includes a major update"; fi

  local file status patch removed added files=0 old_versions="" new_versions=""
  while IFS=$'\t' read -r file status; do
    files=$((files + 1))
    if ! [[ "$file" =~ $ALLOWED_FILES ]]; then
      echo "changes $file, which isn't a dependency file"
      continue
    fi
    [[ "$status" == "modified" ]] || echo "$file is $status, not modified"
    patch=$(FILE="$file" gh api --paginate "repos/$REPO/pulls/$pr/files" \
      --jq '.[] | select(.filename == env.FILE) | .patch // ""')
    if [[ -z "$patch" ]]; then
      echo "$file has no diff to check (too large?)"
      continue
    fi
    old_versions+=$(gem_versions "$file" - <<< "$patch" | sed "s|^|$file:|")$'\n'
    new_versions+=$(gem_versions "$file" + <<< "$patch" | sed "s|^|$file:|")$'\n'
    if [[ "$file" == "Gemfile.lock" ]]; then
      if grep -qE '^\+ *(remote|revision|ref|branch|tag|glob|submodules):|^\+(GIT|PATH|PLUGIN SOURCE)$' <<< "$patch"; then
        echo "Gemfile.lock adds a gem source (remote, git or path)"
      fi
    else
      removed=$(grep -E '^-' <<< "$patch" | cut -c2- | normalise_versions | sort || true)
      added=$(grep -E '^\+' <<< "$patch" | cut -c2- | normalise_versions | sort || true)
      [[ -n "$added" && "$removed" == "$added" ]] || echo "$file changes more than version numbers"
    fi
  done < <(gh api --paginate "repos/$REPO/pulls/$pr/files" --jq '.[] | [.filename, .status] | @tsv')
  [[ "$files" -gt 0 ]] || echo "PR changes no files (or they couldn't be read)"

  # Pairs each gem's old and new version; gems only added or only removed have no pair
  LC_ALL=C join <(grep -v '^$' <<< "$old_versions" | LC_ALL=C sort -k1,1 || true) \
       <(grep -v '^$' <<< "$new_versions" | LC_ALL=C sort -k1,1 || true) |
    sed -E 's|^[^:]+:||' | version_changes_needing_review
}

# Logins of people with write access who approved the PR at its current head commit.
# Organisation membership isn't enough: in a public repo any member can approve, and
# collaborators can have read access only
approvers() {
  local pr=$1 head_sha=$2 login permission
  while IFS= read -r login; do
    [[ -n "$login" ]] || continue
    # admin, write or read ("maintain" reads as write); none or an error counts as no access
    permission=$(gh api "repos/$REPO/collaborators/$login/permission" --jq '.permission' 2> /dev/null || true)
    if [[ "$permission" == "admin" || "$permission" == "write" ]]; then echo "$login"; fi
  done < <(SHA="$head_sha" gh api --paginate "repos/$REPO/pulls/$pr/reviews" --jq '.[]
    | select(.state == "APPROVED" and .commit_id == env.SHA) | .user.login' | sort -u)
}

guard() {
  local pr=$1 author head_sha reasons approved
  IFS=$'\t' read -r author head_sha < <(gh api "repos/$REPO/pulls/$pr" --jq '[.user.login, .head.sha] | @tsv')
  if ! is_bot "$author"; then
    summary "✅ Not a dependency bot PR: the usual review applies."
    return 0
  fi
  reasons=$(reasons_not_safe "$pr")
  if [[ -z "$reasons" ]]; then
    summary "✅ Safe to merge without a review: the merge workflow merges it once all checks pass."
    return 0
  fi
  approved=$(approvers "$pr" "$head_sha")
  if [[ -n "$approved" ]]; then
    summary "✅ Approved by $(paste -sd, - <<< "$approved" | sed 's/,/, /g') at the latest commit."
    return 0
  fi
  summary "❌ Needs a review before it can merge:"
  while IFS= read -r reason; do summary "- $reason"; done <<< "$reasons"
  return 1
}

# Prints why the checks of a commit don't allow merging yet; prints nothing if they all passed
checks_not_passed() {
  local sha=$1 name status conclusion app check seen=""
  # filter=latest (the default) gives the latest run of each check
  while IFS=$'\t' read -r name status conclusion app; do
    if [[ " $REQUIRED_CHECKS " == *" $name "* && "$app" != "github-actions" ]]; then
      echo "check $name comes from $app, not from GitHub Actions"
      continue
    fi
    seen+="$name"$'\n'
    if [[ "$status" != "completed" ]]; then
      echo "check $name is $status"
    elif [[ ! "$conclusion" =~ ^(success|neutral|skipped)$ ]]; then
      echo "check $name: $conclusion"
    elif [[ " $REQUIRED_CHECKS " == *" $name "* && "$conclusion" != "success" ]]; then
      echo "required check $name: $conclusion"
    fi
  done < <(gh api --paginate "repos/$REPO/commits/$sha/check-runs?per_page=100" \
    --jq '.check_runs[] | [.name, .status, (.conclusion // "-"), (.app.slug // "-")] | @tsv')
  for check in $REQUIRED_CHECKS; do
    grep -qx "$check" <<< "$seen" || echo "required check $check hasn't run"
  done
  # Commit statuses, e.g. Renovate's renovate/stability-days. With none, the combined state
  # reads pending, so only look at it when there are some
  local total state
  IFS=$'\t' read -r total state < <(gh api "repos/$REPO/commits/$sha/status" --jq '[.total_count, .state] | @tsv')
  if ! [[ "$total" =~ ^[0-9]+$ ]]; then
    echo "commit statuses couldn't be read"
  elif [[ "$total" -gt 0 && "$state" != "success" ]]; then
    echo "commit statuses are $state"
  fi
}

# Asks Dependabot to rebase a PR that is behind its base branch, once per head commit
request_rebase() {
  local pr=$1 head_sha=$2 committed asked
  committed=$(gh api "repos/$REPO/commits/$head_sha" --jq '.commit.committer.date')
  asked=$(SINCE="$committed" gh api --paginate "repos/$REPO/issues/$pr/comments" \
    --jq '.[] | select(.created_at > env.SINCE and (.body | startswith("@dependabot rebase"))) | .id')
  if [[ -n "$asked" ]]; then
    log "  already asked Dependabot to rebase it"
  elif [[ "$DRY_RUN" == "true" ]]; then
    log "  dry run: would ask Dependabot to rebase it"
  else
    gh api --silent "repos/$REPO/issues/$pr/comments" -f body='@dependabot rebase'
    log "  asked Dependabot to rebase it"
  fi
}

merge() {
  local pr author base head_sha reasons not_passed behind mergeable merged=0
  summary "Dependency bot PRs ($([[ "$DRY_RUN" == "true" ]] && echo "dry run, nothing is merged" || echo "merging")):"
  while IFS=$'\t' read -r pr author base head_sha; do
    is_bot "$author" || continue
    log "#$pr ($author)"
    reasons=$(reasons_not_safe "$pr")
    if [[ -n "$reasons" ]]; then
      summary "- #$pr needs a review: $(paste -sd';' - <<< "$reasons" | sed 's/;/; /g')"
      continue
    fi
    not_passed=$(checks_not_passed "$head_sha")
    if [[ -n "$not_passed" ]]; then
      summary "- #$pr waits for its checks: $(paste -sd';' - <<< "$not_passed" | sed 's/;/; /g')"
      continue
    fi
    behind=$(gh api "repos/$REPO/compare/$base...$head_sha" --jq '.behind_by' || true)
    if ! [[ "$behind" =~ ^[0-9]+$ ]]; then
      summary "- #$pr: couldn't compare it with $base"
      continue
    elif [[ "$behind" -gt 0 ]]; then
      summary "- #$pr is $behind commits behind $base: Dependabot has to rebase it"
      if [[ "$author" == "dependabot[bot]" ]]; then request_rebase "$pr" "$head_sha"; fi
      continue
    fi
    mergeable=$(gh api "repos/$REPO/pulls/$pr" --jq '.mergeable' || true)
    if [[ "$mergeable" != "true" ]]; then
      summary "- #$pr isn't mergeable yet (mergeable: $mergeable)"
      continue
    fi
    if [[ "$DRY_RUN" == "true" ]]; then
      summary "- #$pr would be merged"
      continue
    fi
    # sha makes GitHub refuse the merge if the PR changed since it was checked
    if gh api --silent -X PUT "repos/$REPO/pulls/$pr/merge" -f merge_method=merge -f sha="$head_sha"; then
      summary "- #$pr merged"
      merged=$((merged + 1))
    else
      summary "- #$pr couldn't be merged (see the log)"
    fi
  done < <(gh api --paginate "repos/$REPO/pulls?state=open&per_page=100" \
    --jq '.[] | [.number, .user.login, .base.ref, .head.sha] | @tsv')
  log "merged $merged PRs"
}

rerun_guard() {
  local pr=$1 head_sha run_id conclusion
  head_sha=$(gh api "repos/$REPO/pulls/$pr" --jq '.head.sha')
  IFS=$'\t' read -r run_id conclusion < <(SHA="$head_sha" gh api \
    "repos/$REPO/actions/workflows/$GUARD_WORKFLOW/runs?event=pull_request_target&per_page=20" \
    --jq '[.workflow_runs[] | select(.head_sha == env.SHA)][0] // {} | [.id // "-", .conclusion // "-"] | @tsv')
  if [[ "$run_id" == "-" || -z "$run_id" ]]; then
    log "no guard run for #$pr at ${head_sha:0:7}"
  elif [[ "$conclusion" == "failure" ]]; then
    gh api --silent -X POST "repos/$REPO/actions/runs/$run_id/rerun-failed-jobs"
    log "re-running guard run $run_id for #$pr"
  else
    log "guard run $run_id for #$pr is ${conclusion/#-/still running}: nothing to re-run"
  fi
}

case "${1:-}" in
  guard) guard "${2:?PR number missing}" ;;
  merge) merge ;;
  rerun-guard) rerun_guard "${2:?PR number missing}" ;;
  *) log "usage: $0 guard <pr> | merge | rerun-guard <pr>"; exit 2 ;;
esac
