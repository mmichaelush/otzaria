"""The "CI required" status that the version PR driver posts for its own PR.

A PR created with GITHUB_TOKEN starts no workflow, so a Ruleset that requires "CI required" would
block the release version bump forever. merge_version_bump.vouch_for_version_commit posts that status,
but only for a commit that update_version.sh itself could have produced. The fixture runs the real
script on copies of the real files, so a change to the script that this guard does not know fails here.
"""
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from release import merge_version_bump as bump

ROOT = Path(__file__).resolve().parents[3]
FILES = ["tool/version/update_version.sh", "tool/version/version.json", "pubspec.yaml", "lib/main.dart",
         "macos/Runner.xcodeproj/project.pbxproj", "installer/otzaria.iss", "installer/otzaria_full.iss",
         ".gitignore", "assets/יומן שינויים.md"]


class VersionBumpStatusTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        # The full path: on Windows a bare "bash" resolves to the WSL launcher in System32 first.
        cls.bash = shutil.which("bash")
        if cls.bash is None or subprocess.run([cls.bash, "-c", "true"], capture_output=True).returncode != 0:
            raise unittest.SkipTest("a working bash is needed to run update_version.sh")

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        previous = os.getcwd()
        self.addCleanup(os.chdir, previous)
        self.repo = Path(tmp.name)
        for name in FILES:
            target = self.repo / name
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / name, target)
        os.chdir(self.repo)
        bump.git("init", "-q", "-b", "dev")
        bump.git("config", "user.name", "Version Bot")
        bump.git("config", "user.email", "fixture@example.invalid")
        bump.git("config", "core.autocrlf", "false")
        bump.git("add", "-f", ".")
        bump.git("commit", "-qm", "trigger")
        self.trigger = bump.git("rev-parse", "HEAD")
        Path("tool/version/version.json").write_text('{\n  "version": "9.9.9",\n  "hotfix": 2\n}\n', newline="\n")
        subprocess.run([self.bash, "tool/version/update_version.sh"], check=True, stdout=subprocess.DEVNULL)
        self.head = bump.git("rev-parse", "HEAD")
        self.posts = []
        self.api_mock = patch.object(bump, "api", lambda path, method="GET", **body: self.posts.append((path, method, body)))
        self.api_mock.start()
        self.addCleanup(self.api_mock.stop)

    def amend(self):
        bump.git("add", "-f", "-A")
        bump.git("commit", "-q", "--amend", "--no-edit")
        self.head = bump.git("rev-parse", "HEAD")

    def refused(self, pattern):
        with self.assertRaisesRegex(ValueError, pattern):
            bump.vouch_for_version_commit(self.trigger, self.head)
        self.assertEqual(self.posts, [])

    def test_the_real_script_output_gets_the_status_on_that_commit_only(self):
        changed = bump.git("diff", "--name-only", self.trigger, self.head)
        self.assertIn("pubspec.yaml", changed)
        self.assertIn("lib/main.dart", changed)
        bump.vouch_for_version_commit(self.trigger, self.head)
        self.assertEqual(len(self.posts), 1)
        path, method, body = self.posts[0]
        self.assertEqual((path, method), (f"statuses/{self.head}", "POST"))
        self.assertEqual((body["state"], body["context"]), ("success", "CI required"))
        self.assertLessEqual(len(body["description"]), 140)

    def test_an_extra_line_in_a_version_file_is_refused(self):
        with Path("lib/main.dart").open("a", encoding="utf-8", newline="\n") as handle:
            handle.write("void injected() {}\n")
        self.amend()
        self.refused("does not write: lib/main.dart")

    def test_a_version_line_with_different_content_is_refused(self):
        main = Path("lib/main.dart")
        main.write_text(re.sub(r"(const int _latestReleasedBuildNumber = [0-9]+);", r"\1 + evil();",
                               main.read_text(encoding="utf-8")), encoding="utf-8", newline="\n")
        self.amend()
        self.refused("does not write: lib/main.dart")

    def test_another_file_is_refused(self):
        Path("tool/release").mkdir(parents=True, exist_ok=True)
        Path("tool/release/payload.py").write_text("print('x')\n", newline="\n")
        self.amend()
        self.refused("existing regular files: tool/release/payload.py")

    def test_a_changelog_with_more_than_the_heading_is_refused(self):
        changelog = Path(bump.CHANGELOG)
        changelog.write_text(changelog.read_text(encoding="utf-8") + "\n* injected note\n", encoding="utf-8", newline="\n")
        self.amend()
        self.refused("more than the changelog heading")

    def test_a_mode_change_is_refused(self):
        bump.git("update-index", "--chmod=+x", "pubspec.yaml")
        bump.git("commit", "-q", "--amend", "--no-edit")
        self.head = bump.git("rev-parse", "HEAD")
        self.refused("existing regular files: pubspec.yaml")

    def test_a_commit_that_is_not_a_direct_child_is_refused(self):
        Path("unrelated.txt").write_text("x", newline="\n")
        bump.git("add", "unrelated.txt")
        bump.git("commit", "-qm", "unrelated")
        self.head = bump.git("rev-parse", "HEAD")
        self.refused("direct child")

    def test_a_commit_without_the_version_file_is_refused(self):
        bump.git("reset", "-q", "--hard", self.trigger)
        Path("pubspec.yaml").write_text(Path("pubspec.yaml").read_text(encoding="utf-8").replace("version: ", "version: 1", 1),
                                        encoding="utf-8", newline="\n")
        bump.git("commit", "-qam", "x")
        self.head = bump.git("rev-parse", "HEAD")
        self.refused("tool/version/version.json")


if __name__ == "__main__":
    unittest.main()
