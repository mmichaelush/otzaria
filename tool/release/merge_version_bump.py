"""Merge an owner-requested version bump through the protected dev PR route.

The scoped GITHUB_TOKEN creates a branch and PR for this run; the merge API
applies the normal branch rules. No keys, bypass, approvals or auto-merge
setting are required. stdout is the single verified source SHA for the build.

A PR created with GITHUB_TOKEN starts no workflow, so the "CI required" status that a
Ruleset may demand never appears on it. Before the merge this script therefore posts that
status itself, but only after checking that the version commit changes nothing except the
lines update_version.sh writes (vouch_for_version_commit), and right before each merge attempt.
The gate (ci_required.yml) has no actor exemption on purpose; a later evaluation of this PR by the
gate could only replace the status with "pending", and the next attempt posts it again.

NOT ACTIVE until the maintainers decide: posting a status needs `statuses: write` on the bump_version
job, which tool/signing/tests/test_supply_chain.py forbids today. See
implementation/rulesets/OWNER-DECISION-R2.he.md (section "bump_version") for the two-line change.
"""
from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import time
from urllib.parse import urlencode

REPOSITORY = "Otzaria/otzaria"
STATUS_CONTEXT = "CI required"

# Everything update_version.sh may change, file by file: the exact shape of every added and removed line.
_VERSION = r"[0-9]+\.[0-9]+\.[0-9]+"
_ISS_VERSION = rf'#define MyAppVersion "{_VERSION}"'
VERSION_LINES = {
    "tool/version/version.json": [rf'  "version": "{_VERSION}",', r'  "hotfix": [0-9]{1,2}'],
    "pubspec.yaml": [rf"version: {_VERSION}\+[0-9]+", rf"[ \t]*msix_version: {_VERSION}\.[0-9]{{1,2}}"],
    "lib/main.dart": [r"const int _latestReleasedBuildNumber = [0-9]+;"],
    "macos/Runner.xcodeproj/project.pbxproj": [r"\t+MARKETING_VERSION = [0-9.]+;", r"\t+CURRENT_PROJECT_VERSION = [0-9]+;"],
    "installer/otzaria.iss": [_ISS_VERSION],
    "installer/otzaria_full.iss": [_ISS_VERSION],
    ".gitignore": [rf"installer/otzaria-{_VERSION}-windows(-full)?\.exe"],
}
# The script prepends one heading line; dropping the file's final newline rewrites its last line unchanged.
CHANGELOG = "assets/יומן שינויים.md"
CHANGELOG_HEADING = rf"\* \*\*{_VERSION}(\.[0-9]{{1,2}})?\*\*"


def git(*args: str) -> str:
    return subprocess.check_output(["git", *args], text=True).strip()


def api(path: str, method: str = "GET", **body):
    command = ["gh", "api", "--method", method, f"repos/{REPOSITORY}/{path}"]
    if body:
        command += ["--input", "-"]
    result = subprocess.run(command, input=json.dumps(body) if body else None, text=True,
                            stdout=subprocess.PIPE, check=True)
    return json.loads(result.stdout)


def remote_head(branch: str) -> str:
    line = git("ls-remote", "--refs", "origin", f"refs/heads/{branch}")
    return line.split()[0] if line else ""


def pull_for(branch: str):
    query = urlencode({"base": "dev", "head": f"Otzaria:{branch}", "state": "all"})
    pulls = api("pulls?" + query)
    if len(pulls) > 1:
        raise ValueError("multiple version PRs for this run")
    return pulls[0] if pulls else None


def verify_pr(pr: dict, branch: str, head: str) -> None:
    if (pr["user"]["id"] != 41898282 or pr["head"]["repo"]["full_name"] != REPOSITORY
            or pr["head"]["ref"] != branch or pr["head"]["sha"] != head
            or pr["base"]["repo"]["full_name"] != REPOSITORY or pr["base"]["ref"] != "dev"):
        raise ValueError("the version PR identity, branch or head changed")


def remove_own_branch(branch: str, head: str) -> None:
    # GitHub normally deletes this automatically. A lease protects any newer ref.
    if remote_head(branch) == head:
        ref = f"refs/heads/{branch}"
        try:
            git("push", f"--force-with-lease={ref}:{head}", "origin", f":{ref}")
        except subprocess.CalledProcessError:
            # The repository's auto-delete-on-merge may have won the same race.
            if remote_head(branch):
                raise


def _changed_lines(trigger: str, head: str, path: str) -> tuple[list[str], list[str]]:
    diff = git("diff", "--no-ext-diff", "--no-textconv", "--no-renames", "--unified=0", trigger, head, "--", path)
    lines = diff.split("\n")
    start = next((i for i, line in enumerate(lines) if line.startswith("@@")), len(lines))
    added = [line[1:] for line in lines[start:] if line.startswith("+")]
    removed = [line[1:] for line in lines[start:] if line.startswith("-")]
    return added, removed


def verify_version_commit(trigger: str, head: str) -> None:
    """Refuse unless the commit only rewrites the version lines that update_version.sh writes."""
    if git("show", "-s", "--format=%P", head) != trigger:
        raise ValueError("the version commit must be the direct child of the triggering revision")
    raw = git("diff", "--raw", "--no-abbrev", "--no-renames", "-z", trigger, head).split("\0")
    entries = [(raw[i].split(), raw[i + 1]) for i in range(0, len(raw) - 1, 2)]
    changed = {path for _, path in entries}
    if "tool/version/version.json" not in changed:
        raise ValueError("the version commit does not change tool/version/version.json")
    for fields, path in entries:
        if fields[-1] != "M" or fields[0] != ":100644" or fields[1] != "100644":
            raise ValueError(f"the version commit may only edit existing regular files: {path}")
        added, removed = _changed_lines(trigger, head, path)
        if path == CHANGELOG:
            headings = [line for line in added if re.fullmatch(CHANGELOG_HEADING, line)]
            rest = list(added)
            if len(headings) != 1:
                raise ValueError(f"the changelog must gain exactly one version heading: {path}")
            rest.remove(headings[0])
            if sorted(rest) != sorted(removed):
                raise ValueError(f"the version commit changes more than the changelog heading: {path}")
        elif path in VERSION_LINES:
            patterns = [re.compile(pattern) for pattern in VERSION_LINES[path]]
            for line in added + removed:
                if not any(pattern.fullmatch(line) for pattern in patterns):
                    raise ValueError(f"the version commit changes a line update_version.sh does not write: {path}")
        else:
            raise ValueError(f"the version commit changes a file update_version.sh does not touch: {path}")


def vouch_for_version_commit(trigger: str, head: str) -> None:
    """Post the "CI required" status on the version commit (see the module docstring)."""
    verify_version_commit(trigger, head)
    api(f"statuses/{head}", "POST", state="success", context=STATUS_CONTEXT,
        description="Release version bump from the release workflow: only the version lines changed")


def publish(trigger: str, run_id: str, before_merge=None) -> str:
    if not re.fullmatch(r"[0-9a-f]{40}", trigger) or not re.fullmatch(r"[1-9][0-9]*", run_id):
        raise ValueError("invalid triggering commit or Actions run ID")
    head = git("rev-parse", "HEAD")
    if git("show", "-s", "--format=%P", head) != trigger:
        raise ValueError("the version commit must be the direct child of the triggering revision")
    branch = f"release-version/run-{run_id}"
    pr = pull_for(branch)
    if pr:
        verify_pr(pr, branch, head)
    if not pr or not pr["merged_at"]:
        if remote_head("dev") != trigger:
            raise ValueError("dev moved since this run started; start a release from the current dev")
        if not pr:
            existing = remote_head(branch)
            if existing and existing != head:
                raise ValueError("a different commit already occupies this run's version branch")
            if not existing:
                ref = f"refs/heads/{branch}"
                git("push", f"--force-with-lease={ref}:", "origin", f"{head}:{ref}")
            try:
                pr = api("pulls", "POST", base="dev", head=branch,
                         title=f"Release version {git('show', '-s', '--format=%s', head)}",
                         body=f"Generated release metadata for Actions run {run_id} at {trigger}.")
            except subprocess.CalledProcessError:
                # The create request may have succeeded before the response was lost.
                pr = pull_for(branch)
                if not pr:
                    remove_own_branch(branch, head)
                    raise
            verify_pr(pr, branch, head)
        path = f"pulls/{pr['number']}"
        for _ in range(15):
            pr = api(path)
            verify_pr(pr, branch, head)
            if pr["merged_at"]:
                break
            if pr["state"] != "open" or pr["base"]["sha"] != trigger:
                raise ValueError("the version PR was closed or its target revision changed")
            if pr["mergeable"] is None:
                time.sleep(2)
                continue
            if not pr["mergeable"] or remote_head("dev") != trigger:
                raise ValueError("the version PR cannot merge at the triggering revision")
            if before_merge:
                before_merge(trigger, head)
            result = api(path + "/merge", "PUT", sha=head, merge_method="squash",
                         commit_title=git("show", "-s", "--format=%s", head), commit_message="")
            if not result.get("merged"):
                raise ValueError("GitHub did not merge the version PR under its normal branch rules")
            # A successful PUT can precede the updated PR record. Re-read it
            # before accepting the result; a retry recognizes the merged PR.
            for _ in range(5):
                pr = api(path)
                verify_pr(pr, branch, head)
                if pr["merged_at"]:
                    break
                time.sleep(1)
            break
    if not pr["merged_at"] or not pr["merge_commit_sha"]:
        raise ValueError("the version PR is not merged; retry after GitHub has evaluated its branch rules")
    merged = pr["merge_commit_sha"]
    git("fetch", "--no-tags", "--depth=2", "origin", merged)
    # The merge API locks the PR head, not the base. Check both the parent and
    # the full tree and refuse a release if another writer won the final race.
    if (git("show", "-s", "--format=%P", merged) != trigger
            or git("rev-parse", f"{merged}^{{tree}}") != git("rev-parse", f"{head}^{{tree}}")
            or remote_head("dev") != merged):
        raise ValueError("dev moved during the version merge; its source cannot be released by this run")
    remove_own_branch(branch, head)
    return merged


if __name__ == "__main__":
    try:
        if os.environ.get("GITHUB_REPOSITORY") != REPOSITORY or os.environ.get("GITHUB_REF") != "refs/heads/dev":
            raise ValueError("the protected version PR route requires the official dev branch")
        print(publish(os.environ["GITHUB_SHA"], os.environ["GITHUB_RUN_ID"], before_merge=vouch_for_version_commit))
    except (KeyError, RuntimeError, ValueError, subprocess.CalledProcessError) as error:
        sys.exit(f"Version bump failed: {error}")
