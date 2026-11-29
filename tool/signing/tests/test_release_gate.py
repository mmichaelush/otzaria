"""The Release Verification Gate against a realistic fake draft release.

A real signed release folder (gpg, TEST keys) is served by a fake GitHub; attestations are
FAKE Sigstore bundles shaped like GitHub's SLSA build provenance, checked by a verifier double
that mimics the certificate-identity policy (the real cryptographic verification has its own tests
in test_attestation_crypto.py, against a real bundle). Each row of the plan's "check -> on
failure" table is exercised, in both report and enforce mode."""
import base64
import hashlib
import json
import re
import shutil
import subprocess
import tempfile
import unittest
from datetime import date
from pathlib import Path

from signing.common.provider import SigningError
from signing.providers.openpgp import OpenPgpProvider
from signing.release import assets as A
from signing.release import attestation as AT
from signing.release import cli as release_cli
from signing.release import gate as G
from signing.release import sums as S

SCRIPTS = Path(__file__).resolve().parent.parent / "scripts"
BASH = shutil.which("bash")
HAVE_GPG = bool(BASH and shutil.which("gpg"))

REPO = "Otzaria/otzaria"
TAG = "1.0+5"
TRIGGER = "t" * 40
SOURCE = "s" * 40
RUN = "777"
REF = "refs/heads/dev"


def statement(asset, *, repo=REPO, path=G.WORKFLOW_PATH, ref=REF, commit=TRIGGER, run=RUN, sha=None, ptype=G.PROVENANCE_TYPE):
    return {
        "_type": "https://in-toto.io/Statement/v1",
        "subject": [{"name": asset.name, "digest": {"sha256": sha or asset.sha256}}],
        "predicateType": ptype,
        "predicate": {
            "buildDefinition": {
                "externalParameters": {"workflow": {"ref": ref, "repository": f"https://github.com/{repo}", "path": path}},
                "resolvedDependencies": [{"uri": f"git+https://github.com/{repo}@{ref}", "digest": {"gitCommit": commit}}],
            },
            "runDetails": {"metadata": {"invocationId": f"https://github.com/{repo}/actions/runs/{run}/attempts/1"}},
        },
    }


def bundle(asset, identity=None, bad_signature=False, **statement_overrides):
    """A fake bundle: the certificate identity it was 'signed' with and the statement it carries."""
    return {"fake": True, "identity": identity or {}, "badSignature": bad_signature,
            "statement": statement(asset, **statement_overrides)}


class FakeVerifier:
    """Stands in for SigstoreVerifier: the same identity rules, without any cryptography."""

    def verify(self, bundle_json, expected):
        if not bundle_json.get("fake"):
            raise AT.AttestationError("malformed bundle")
        if bundle_json.get("badSignature"):
            raise AT.AttestationError("signature/identity check failed: invalid signature")
        identity = {"repository": expected.repository, "path": expected.workflow_path, "ref": expected.allowed_refs[0] if expected.allowed_refs else "",
                    "commit": expected.trigger_commit, "run": expected.run_id}
        identity.update(bundle_json.get("identity", {}))
        problems = []
        if identity["repository"] != expected.repository:
            problems.append("repository")
        if identity["path"] != expected.workflow_path:
            problems.append("workflow")
        if identity["ref"] not in expected.allowed_refs:
            problems.append("ref")
        if identity["commit"] != expected.trigger_commit:
            problems.append("commit")
        if identity["run"] != expected.run_id:
            problems.append("run")
        if problems:
            raise AT.AttestationError("signature/identity check failed: certificate identity differs in " + ", ".join(problems))
        return AT.DSSE_PAYLOAD_TYPE, json.dumps(bundle_json["statement"]).encode()


class FakeGitHub:
    def __init__(self, folder: Path, extra_assets=()):
        self.folder = folder
        self.assets = []
        self.bundles = {}
        for index, path in enumerate(sorted(p for p in folder.iterdir() if p.is_file())):
            digest = hashlib.sha256(path.read_bytes()).hexdigest()
            self.assets.append({"id": index + 1, "name": path.name, "size": path.stat().st_size,
                                "digest": f"sha256:{digest}", "state": "uploaded"})
        self.assets += list(extra_assets)

    def attest_everything(self):
        """A good attestation for every file of the draft, the signature files included."""
        for a in self.assets:
            digest = a["digest"][len("sha256:"):]
            self.bundles[digest] = [bundle(A.Asset(a["name"], a["size"], digest))]

    def list_assets(self):
        return [dict(a) for a in self.assets]

    def download_asset(self, asset, destination):
        shutil.copy(self.folder / asset["name"], destination)

    def attestations(self, sha256):
        return self.bundles.get(sha256, [])


def real_assets(folder: Path):
    return [A.Asset(p.name, p.stat().st_size, hashlib.sha256(p.read_bytes()).hexdigest())
            for p in sorted(folder.iterdir()) if p.is_file() and p.name not in A.EXCLUDED_FROM_SUMS]


class PureChecksTest(unittest.TestCase):
    def test_run_policy_official_release_rules(self):
        ok = {"windows": True, "macos": True, "linux-rpm": True, "release-manifest": True}
        self.assertEqual(G.check_run_policy(event="workflow_dispatch", ref="refs/heads/dev", create_release=True, secrets_present=ok), [])
        self.assertEqual(G.check_run_policy(event="workflow_dispatch", ref="refs/tags/1.0", create_release=True, secrets_present=ok), [])
        bad_ref = G.check_run_policy(event="workflow_dispatch", ref="refs/heads/feature-x", create_release=True, secrets_present=ok)
        self.assertEqual([(f.check, f.severity) for f in bad_ref], [("run-policy", "hard")])
        missing = G.check_run_policy(event="workflow_dispatch", ref=REF, create_release=True, secrets_present=dict(ok, windows=False, **{"release-manifest": False}))
        self.assertEqual(len(missing), 2)
        self.assertEqual({f.severity for f in missing}, {"block"})  # completeness: relaxed by report mode

    def test_report_mode_never_lets_production_signing_run_from_an_unauthorised_ref(self):
        ok = {"windows": True}
        findings = G.check_run_policy(event="workflow_dispatch", ref="refs/heads/feature-x", create_release=True, secrets_present=ok)
        allowed, lines = G.decide(findings, "report")
        self.assertFalse(allowed, "report mode must not allow production signing from feature-x")
        self.assertTrue(lines[0].startswith("::error::"))

    def test_run_policy_ignores_runs_that_publish_nothing(self):
        for event, create in (("workflow_dispatch", False), ("pull_request", True), ("release", True)):
            self.assertEqual(G.check_run_policy(event=event, ref="refs/heads/whatever", create_release=create, secrets_present={"windows": False}), [])

    def test_test_keys_are_refused_in_the_official_repository_outside_validation(self):
        findings = G.check_run_policy(event="workflow_dispatch", ref=REF, create_release=False, secrets_present={},
                                      repository="Otzaria/otzaria", signing_environment="test")
        self.assertEqual([f.severity for f in findings], ["hard"])
        # ...but they are fine in a fork / test repository
        self.assertEqual(G.check_run_policy(event="workflow_dispatch", ref=REF, create_release=False, secrets_present={},
                                            repository="someone/fork", signing_environment="test"), [])

    def test_a_signing_validation_run_has_no_release_and_only_test_keys(self):
        ok = G.check_run_policy(event="workflow_dispatch", ref="refs/heads/feature-x", create_release=False, secrets_present={},
                                validation=True, repository="Otzaria/otzaria", signing_environment="test")
        self.assertEqual(ok, [], "validation may run from any ref in the official repository")
        publish = G.check_run_policy(event="workflow_dispatch", ref=REF, create_release=True, secrets_present={}, validation=True, signing_environment="test")
        self.assertEqual([f.severity for f in publish], ["hard"])
        prod = G.check_run_policy(event="workflow_dispatch", ref=REF, create_release=False, secrets_present={}, validation=True, signing_environment="production")
        self.assertEqual([f.severity for f in prod], ["hard"])
        self.assertEqual(G.check_run_policy(event="x", ref=REF, create_release=False, secrets_present={}, signing_environment="staging")[0].severity, "hard")

    def test_allowed_refs(self):
        for good in ("refs/heads/dev", "refs/heads/main", "refs/tags/1.2.3+4"):
            self.assertEqual(G.allowed_refs_for(good), [good])
        for bad in ("refs/heads/dev2", "refs/heads/x/dev", "refs/pull/5/merge", "", "dev"):
            self.assertEqual(G.allowed_refs_for(bad), [], bad)
        self.assertEqual(G.allowed_refs_for("refs/heads/anything", validation=True), ["refs/heads/anything"])

    def test_decide_report_never_blocks_enforce_blocks(self):
        findings = [G.Finding("x", "bad"), G.Finding("y", "meh", severity="warn")]
        allowed, lines = G.decide(findings, "report")
        self.assertTrue(allowed)
        self.assertTrue(all(l.startswith("::warning::") for l in lines))
        allowed, lines = G.decide(findings, "enforce")
        self.assertFalse(allowed)
        self.assertTrue(lines[0].startswith("::error::") and lines[1].startswith("::warning::"))
        self.assertTrue(G.decide([G.Finding("y", "meh", severity="warn")], "enforce")[0])
        self.assertFalse(G.decide([G.Finding("h", "no", severity="hard")], "report")[0])

    def test_signature_files_must_all_be_present(self):
        names = list(G.SIGNATURE_FILES) + ["a.zip"]
        self.assertEqual(G.check_signature_files([{"name": n} for n in names]), [])
        for missing in G.SIGNATURE_FILES:
            findings = G.check_signature_files([{"name": n} for n in names if n != missing])
            self.assertTrue(any(missing in f.message for f in findings), missing)

    def test_the_legacy_release_manifest_and_its_signature_are_mandatory(self):
        self.assertIn(A.LEGACY_MANIFEST, G.SIGNATURE_FILES)
        self.assertIn(A.LEGACY_MANIFEST + ".asc", G.SIGNATURE_FILES)

    def test_required_build_jobs(self):
        self.assertEqual(G.check_required_records(["a", "b"], ["a"]), [])
        self.assertTrue(G.check_required_records(["a"], ["a", "windows"]))

    def test_required_records_list_is_the_official_matrix(self):
        names = A.required_records(windows_arm64=True)
        self.assertIn("otzaria-release-record-windows-arm64", names)
        self.assertNotIn("otzaria-release-record-windows-arm64", A.required_records(windows_arm64=False))
        for kind in ("deb", "rpm", "raw", "full"):
            for arch in ("x86_64", "aarch64"):
                self.assertIn(f"otzaria-release-record-linux-{kind}-{arch}", names)
        self.assertEqual(len(names), len(set(names)))

    def test_attestation_rules(self):
        asset = A.Asset("a.zip", 1, "a" * 64)
        expected = AT.Expected(REPO, G.WORKFLOW_PATH, [REF], TRIGGER, RUN)

        def check(bundles):
            return G.check_attestations([asset], lambda sha: bundles, expected, FakeVerifier())

        self.assertEqual(check([bundle(asset)]), [])
        cases = {
            "other repository (certificate)": [bundle(asset, identity={"repository": "evil/otzaria"})],
            "other workflow (certificate)": [bundle(asset, identity={"path": ".github/workflows/evil.yml"})],
            "other ref (certificate)": [bundle(asset, identity={"ref": "refs/heads/feature"})],
            "other commit (certificate)": [bundle(asset, identity={"commit": "e" * 40})],
            "other run (certificate)": [bundle(asset, identity={"run": "1"})],
            "invalid signature": [bundle(asset, bad_signature=True)],
            "not a bundle": [{"mediaType": "x"}],
            "other repository (payload)": [bundle(asset, repo="evil/otzaria")],
            "other workflow (payload)": [bundle(asset, path=".github/workflows/evil.yml")],
            "other subject digest": [bundle(asset, sha="b" * 64)],
            "other predicate": [bundle(asset, ptype="https://example.com/other")],
        }
        for name, bundles in cases.items():
            findings = check(bundles)
            self.assertEqual([f.check for f in findings], ["attestation-invalid"], name)
        self.assertEqual([f.check for f in check([])], ["attestation-missing"])
        # one good attestation among bad ones is enough, in any position
        self.assertEqual(check([bundle(asset, bad_signature=True), bundle(asset)]), [])
        self.assertEqual(check([bundle(asset), bundle(asset, bad_signature=True)]), [])

    def test_a_subject_name_mismatch_is_rejected(self):
        asset = A.Asset("a.zip", 1, "a" * 64)
        other = A.Asset("b.zip", 1, "a" * 64)  # same digest, attested under another name
        expected = AT.Expected(REPO, G.WORKFLOW_PATH, [REF], TRIGGER, RUN)
        findings = G.check_attestations([asset], lambda sha: [bundle(other)], expected, FakeVerifier())
        self.assertEqual([f.check for f in findings], ["attestation-invalid"])

    def test_the_api_response_is_reduced_to_bundles_and_pages_are_parsed(self):
        response = {"attestations": [{"bundle": {"a": 1}}, {"bundle": "x"}, {"nope": 1}, "junk"]}
        self.assertEqual(AT.bundles_from_api_response(response), [{"a": 1}])
        self.assertEqual(AT.bundles_from_api_response({}), [])
        pages = AT.parse_paginated('{"attestations": [{"bundle": {"p": 1}}]}\n{"attestations": [{"bundle": {"p": 2}}]}')
        self.assertEqual(len(pages), 2)
        self.assertEqual(sum((AT.bundles_from_api_response(p) for p in pages), []), [{"p": 1}, {"p": 2}])

    def test_recheck_blocks_an_asset_replaced_added_or_removed_after_verification(self):
        verified = {"releaseAssets": {"a.zip": "sha256:" + "a" * 64, "b.zip": "sha256:" + "b" * 64}}
        same = [{"name": "a.zip", "digest": "sha256:" + "a" * 64}, {"name": "b.zip", "digest": "sha256:" + "b" * 64}]
        draft = {"draft": True}
        self.assertEqual(G.recheck_release(draft, same, verified, expect_draft=True), [])
        replaced = [dict(same[0], digest="sha256:" + "c" * 64), same[1]]
        added = same + [{"name": "evil.exe", "digest": "sha256:" + "d" * 64}]
        removed = same[:1]
        for assets, check in ((replaced, "asset-replaced"), (added, "asset-added"), (removed, "asset-removed")):
            findings = G.recheck_release(draft, assets, verified, expect_draft=True)
            self.assertEqual([f.check for f in findings], [check])
            self.assertEqual(findings[0].severity, "hard")
            self.assertFalse(G.decide(findings, "report")[0], "report mode must not publish a changed release either")

    def test_recheck_checks_the_state_of_the_release_and_warns_when_it_is_not_immutable(self):
        verified = {"releaseAssets": {}}
        self.assertEqual([f.check for f in G.recheck_release({"draft": False}, [], verified, expect_draft=True)], ["release-state"])
        self.assertEqual([f.check for f in G.recheck_release({"draft": True}, [], verified, expect_draft=False)], ["release-state", "immutable-release"])
        published = G.recheck_release({"draft": False, "immutable": True}, [], verified, expect_draft=False)
        self.assertEqual(published, [])
        warn = G.recheck_release({"draft": False, "immutable": False}, [], verified, expect_draft=False)
        self.assertEqual([(f.check, f.severity) for f in warn], [("immutable-release", "warn")])

    def test_a_manifest_signed_under_another_keyring_version_is_refused(self):
        manifest = {"repository": REPO, "releaseTag": TAG, "triggerCommit": TRIGGER, "sourceCommit": SOURCE,
                    "workflowRunId": RUN, "publisher": "otzaria.org", "project": "Otzaria", "assets": [], "keyringVersion": 3}
        kw = dict(repository=REPO, release_tag=TAG, trigger_commit=TRIGGER, source_commit=SOURCE, run_id=RUN, sums_text=f"{'a' * 64}  a.zip" + chr(10))
        self.assertEqual([f.message for f in G.check_manifest(manifest, keyring_version=3, **kw) if "keyring" in f.message], [])
        stale = G.check_manifest(manifest, keyring_version=4, **kw)
        self.assertTrue(any("keyringVersion is 3, the keyring is at 4" in f.message for f in stale))
        self.assertFalse(any("keyringVersion" in f.message for f in G.check_manifest(manifest, **kw)), "not enforced when the keyring has no version")

    def test_native_signature_evidence_rules(self):
        exe = A.Asset("otzaria-1.0-windows.exe", 5, "e" * 64)
        rpm = A.Asset("otzaria-1.0-linux-x86_64.rpm", 5, "f" * 64)
        zipf = A.Asset("otzaria-windows.zip", 5, "d" * 64)
        good = {exe.name: {"name": exe.name, "sha256": exe.sha256, "method": "authenticode", "verified": True, "signer": "AA"},
                rpm.name: {"name": rpm.name, "sha256": rpm.sha256, "method": "rpm", "verified": True, "signer": "BB"}}
        auth = {"authenticode": {"AA"}, "rpm": {"BB"}}
        self.assertEqual(G.check_native_signatures([exe, rpm, zipf], good, auth), [])
        missing = G.check_native_signatures([exe, rpm], {exe.name: good[exe.name]}, auth)
        self.assertEqual([f.check for f in missing], ["native-signature"])
        self.assertIn("rpm", missing[0].message)
        swapped = dict(good, **{exe.name: dict(good[exe.name], sha256="0" * 64)})
        self.assertIn("not the file that was uploaded", G.check_native_signatures([exe], swapped, auth)[0].message)
        failed = dict(good, **{exe.name: dict(good[exe.name], verified=False)})
        self.assertIn("did not verify", G.check_native_signatures([exe], failed, auth)[0].message)
        wrong = dict(good, **{exe.name: dict(good[exe.name], signer="CC")})
        self.assertIn("not an authorised", G.check_native_signatures([exe], wrong, auth)[0].message)
        # a split FULL installer: the evidence names the whole file; its parts have no digest of their own
        part = A.Asset("otzaria-1.0-windows-full.exe.part-001", 5, "9" * 64)
        whole = {"otzaria-1.0-windows-full.exe": {"name": "otzaria-1.0-windows-full.exe", "sha256": "8" * 64, "method": "authenticode", "verified": True, "signer": "AA"}}
        self.assertEqual(G.check_native_signatures([part], whole, auth), [])
        self.assertTrue(G.check_native_signatures([part], {}, auth))

    def test_sums_against_github(self):
        github = [{"name": "a.zip", "digest": "sha256:" + "a" * 64}, {"name": "b.zip", "digest": "sha256:" + "b" * 64},
                  {"name": "SHA256SUMS", "digest": None}]
        good = f"{'a' * 64}  a.zip\n{'b' * 64}  b.zip\n"
        self.assertEqual(G.check_sums_against_github(good, github), [])
        self.assertTrue(G.check_sums_against_github(f"{'c' * 64}  a.zip\n{'b' * 64}  b.zip\n", github))
        self.assertTrue(G.check_sums_against_github(f"{'a' * 64}  a.zip\n", github), "b.zip would be unsigned")
        self.assertTrue(G.check_sums_against_github(good + f"{'d' * 64}  ghost.zip\n", github))
        self.assertEqual(G.check_sums_against_github("garbage", github)[0].check, "sums-malformed")

    def test_key_validity(self):
        keyring = {"keys": [{"id": "k", "purpose": "windows", "environment": "production", "status": "active", "notAfter": "2026-06-10"}]}
        self.assertEqual(G.check_key_validity(keyring, date(2026, 1, 1), [90, 60, 30, 7]), [])
        warn = G.check_key_validity(keyring, date(2026, 5, 1), [90, 60, 30, 7])
        self.assertEqual([f.severity for f in warn], ["warn"])
        expired = G.check_key_validity(keyring, date(2026, 7, 1), [90, 60, 30, 7])
        self.assertEqual([f.severity for f in expired], ["block"])


class AttestationLookupBudgetTest(unittest.TestCase):
    """A repository without attestations (or a slow index) must not cost minutes per asset."""

    def make(self, responses):
        from signing.release.github_api import GitHub

        sleeps = []
        github = GitHub("o/r", "1", retry_budget=30, retry_delay=10, sleep=sleeps.append)
        calls = []

        def fake_gh(args, check=True):
            calls.append(args)
            code, body = responses(len(calls))
            return subprocess.CompletedProcess(args, code, body, b"")

        github._gh = fake_gh
        return github, sleeps, calls

    def test_a_missing_attestation_costs_at_most_the_shared_budget_across_all_assets(self):
        github, sleeps, calls = self.make(lambda n: (1, b""))
        for index in range(100):
            self.assertEqual(github.attestations(f"{index:064x}"), [])
        self.assertEqual(sum(sleeps), 30)  # the whole release waited 30 s, not 100 x 30 s
        self.assertEqual(len(calls), 100 + 3)

    def test_a_late_index_is_found_on_a_retry(self):
        body = json.dumps({"attestations": [{"bundle": {"mediaType": "x"}}]}).encode()
        github, sleeps, calls = self.make(lambda n: (0, body) if n >= 3 else (1, b""))
        self.assertEqual(len(github.attestations("a" * 64)), 1)
        self.assertEqual(sleeps, [10, 10])

    def test_every_page_of_attestations_is_read(self):
        pages = (json.dumps({"attestations": [{"bundle": {"p": 1}}]}) + "\n" + json.dumps({"attestations": [{"bundle": {"p": 2}}]})).encode()
        github, sleeps, calls = self.make(lambda n: (0, pages))
        self.assertEqual(github.attestations("a" * 64), [{"p": 1}, {"p": 2}])
        self.assertIn("--paginate", calls[0])


@unittest.skipUnless(HAVE_GPG, "bash and gpg are required")
class GateScenarioTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        base = Path(cls.tmp.name)
        out = base / "keys"
        result = subprocess.run([BASH, str(SCRIPTS / "new_openpgp_keys.sh"), "--test", "--out", str(out)], capture_output=True, text=True)
        assert result.returncode == 0, result.stderr
        cls.keys = out
        cls.primary = re.search(r"primary key\s+(\w+)", (out / "fingerprints.txt").read_text()).group(1)

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def setUp(self):
        self.work = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.work, ignore_errors=True)
        self.release = self.work / "release"
        self.release.mkdir()
        for name, content in {"otzaria-1.0-windows.exe": b"exe" * 50, "otzaria-android.apk": b"apk" * 50, "otzaria-1.0-linux.deb": b"deb" * 50}.items():
            (self.release / name).write_bytes(content)
        (self.release / A.LEGACY_MANIFEST).write_text('{"legacy": true}\n')
        # job records exactly as upload_release_assets.sh writes them
        records = self.work / "records" / "r1"
        records.mkdir(parents=True)
        (records / A.RECORD_FILE).write_text(json.dumps([{"name": a.name, "size": a.size, "sha256": a.sha256} for a in real_assets(self.release)]))
        self._write_evidence(records)
        self._build_and_sign()

    def _write_evidence(self, records):
        methods = {"otzaria-1.0-windows.exe": "authenticode", "otzaria-android.apk": "apk-v2-v3"}
        (records / G.EVIDENCE_FILE).write_text(json.dumps([
            {"name": a.name, "sha256": a.sha256, "method": methods[a.name], "verified": True, "signer": "AB" * 16}
            for a in real_assets(self.release) if a.name in methods]))

    def _build_and_sign(self):
        common = dict(repository=REPO, release_tag=TAG, source_commit=SOURCE, trigger_commit=TRIGGER,
                      workflow_run_id=RUN, workflow_ref=f"{REPO}/{G.WORKFLOW_PATH}@{REF}", signing_policy="self-signed")
        loaded = A.load_records([self.work / "records"])
        (self.release / A.ASSETS_MANIFEST).write_text(S.build_assets_manifest(loaded, **common))
        (self.release / A.SIGNING_KEY_NAME).write_bytes((self.keys / "otzaria-release-signing-key.asc").read_bytes())
        (self.release / G.VERIFY_DOC).write_text("verify me\n")
        provider = OpenPgpProvider({"authorizedFingerprints": [self.primary],
                                    "secretKey": (self.keys / "release-signing-subkey.secret.asc").read_text()})
        try:
            provider.initialize()
            for name in (A.ASSETS_MANIFEST, A.LEGACY_MANIFEST):
                provider.sign(self.release / name)
            signing_record = self.work / "records" / "r2"
            signing_record.mkdir(parents=True, exist_ok=True)
            extra = [self.release / n for n in (A.ASSETS_MANIFEST, A.ASSETS_MANIFEST + ".asc", A.LEGACY_MANIFEST + ".asc", A.SIGNING_KEY_NAME, G.VERIFY_DOC)]
            (signing_record / A.RECORD_FILE).write_text(json.dumps([
                {"name": p.name, "size": p.stat().st_size, "sha256": hashlib.sha256(p.read_bytes()).hexdigest()} for p in extra]))
            (self.release / A.SUMS_NAME).write_text(S.build_sums(A.load_records([self.work / "records"])))
            provider.sign(self.release / A.SUMS_NAME)
        finally:
            provider.cleanup()

    def github(self):
        github = FakeGitHub(self.release)
        github.attest_everything()
        return github

    def gate(self, github=None, mode="enforce", **override):
        github = github or self.github()
        params = dict(
            github=github, repository=REPO, tag=TAG, trigger_commit=TRIGGER, source_commit=SOURCE, run_id=RUN, ref=REF,
            record_dirs=[self.work / "records"], mode=mode, fingerprints={self.primary},
            keyring={"keys": []}, warning_days=[90, 60, 30, 7], today=date(2026, 6, 1), workdir=self.work / "gate",
            verifier=FakeVerifier(), reproduce=lambda trigger, source: [], required_records=["r1"],
            native_fingerprints={"authenticode": {"AB" * 16}, "apk-v2-v3": {"AB" * 16}},
        )
        params.update(override)
        shutil.rmtree(params["workdir"], ignore_errors=True)
        import contextlib
        import io

        with contextlib.redirect_stdout(io.StringIO()):
            return release_cli.run_gate(**params)

    def assertBlocked(self, result, needle):
        code, lines = result
        self.assertEqual(code, 1, "\n".join(lines))
        self.assertTrue(any(needle in l for l in lines), f"{needle!r} not in\n" + "\n".join(lines))

    def test_a_complete_correct_release_passes(self):
        code, lines = self.gate()
        self.assertEqual(code, 0, "\n".join(lines))
        self.assertIn("publication allowed", lines[-1])
        self.assertEqual([l for l in lines if l.startswith("::")], [])

    def test_missing_signature_file_blocks(self):
        github = self.github()
        github.assets = [a for a in github.assets if a["name"] != "SHA256SUMS.asc"]
        self.assertBlocked(self.gate(github), "SHA256SUMS.asc is not in the release")

    def test_missing_manifest_signature_blocks(self):
        github = self.github()
        github.assets = [a for a in github.assets if a["name"] != A.LEGACY_MANIFEST + ".asc"]
        self.assertBlocked(self.gate(github), A.LEGACY_MANIFEST + ".asc is not in the release")

    def test_an_asset_changed_after_signing_blocks(self):
        github = self.github()
        for a in github.assets:
            if a["name"] == "otzaria-1.0-windows.exe":
                a["digest"] = "sha256:" + "0" * 64
        result = self.gate(github)
        self.assertBlocked(result, "otzaria-1.0-windows.exe")

    def test_an_extra_unsigned_asset_in_the_draft_blocks(self):
        github = self.github()
        github.assets.append({"id": 99, "name": "sneaky.exe", "size": 1, "digest": "sha256:" + "9" * 64, "state": "uploaded"})
        (self.release / "sneaky.exe").write_bytes(b"x")
        self.assertBlocked(self.gate(github), "sneaky.exe")

    def test_a_forged_signature_blocks(self):
        sums = self.release / A.SUMS_NAME
        sums.write_text(sums.read_text().replace("a", "b", 1) if "a" in sums.read_text() else sums.read_text() + "\n")
        github = FakeGitHub(self.release)  # GitHub now reports the modified bytes
        github.attest_everything()
        self.assertBlocked(self.gate(github), "signature")

    def test_the_wrong_pinned_key_blocks(self):
        self.assertBlocked(self.gate(fingerprints={"AB" * 20}), "unauthorized key")

    def test_no_authorized_key_blocks(self):
        self.assertBlocked(self.gate(fingerprints=set()), "no authorized release key")

    def test_missing_attestation_blocks(self):
        github = self.github()
        victim = real_assets(self.release)[0]
        github.bundles.pop(victim.sha256)
        self.assertBlocked(self.gate(github), f"{victim.name} has no attestation")

    def test_the_signature_files_and_sha256sums_need_attestations_too(self):
        for name in (A.SUMS_NAME, A.SUMS_SIGNATURE, A.ASSETS_MANIFEST, A.ASSETS_MANIFEST + ".asc", A.LEGACY_MANIFEST + ".asc", A.SIGNING_KEY_NAME):
            github = self.github()
            digest = next(a["digest"] for a in github.assets if a["name"] == name)[len("sha256:"):]
            github.bundles.pop(digest)
            self.assertBlocked(self.gate(github), f"{name} has no attestation")

    def test_attestation_from_another_repository_blocks(self):
        github = self.github()
        victim = real_assets(self.release)[0]
        github.bundles[victim.sha256] = [bundle(victim, identity={"repository": "evil/otzaria"})]
        self.assertBlocked(self.gate(github), "certificate identity differs in repository")

    def test_attestation_from_another_workflow_blocks(self):
        github = self.github()
        victim = real_assets(self.release)[0]
        github.bundles[victim.sha256] = [bundle(victim, identity={"path": ".github/workflows/other.yml"})]
        self.assertBlocked(self.gate(github), "certificate identity differs in workflow")

    def test_an_attestation_with_an_invalid_signature_blocks(self):
        github = self.github()
        victim = real_assets(self.release)[0]
        github.bundles[victim.sha256] = [bundle(victim, bad_signature=True)]
        self.assertBlocked(self.gate(github), "invalid signature")

    def test_manifest_for_another_tag_blocks(self):
        self.assertBlocked(self.gate(tag="2.0+9"), "releaseTag")

    def test_source_commit_that_is_not_the_reproduced_version_bump_blocks(self):
        self.assertBlocked(self.gate(reproduce=lambda t, s: ["content differs in: lib/backdoor.dart"]), "lib/backdoor.dart")

    def test_a_branch_that_is_not_authorised_blocks_attestations(self):
        self.assertBlocked(self.gate(ref="refs/heads/random-branch"), "certificate identity differs in ref")

    def test_a_missing_build_record_blocks(self):
        self.assertBlocked(self.gate(required_records=["r1", "otzaria-release-record-windows"]), "otzaria-release-record-windows")

    def test_a_platform_asset_without_native_signature_evidence_blocks(self):
        (self.work / "records" / "r1" / G.EVIDENCE_FILE).unlink()
        self.assertBlocked(self.gate(), "requires a authenticode signature")

    def test_evidence_for_a_different_file_than_the_uploaded_one_blocks(self):
        path = self.work / "records" / "r1" / G.EVIDENCE_FILE
        entries = json.loads(path.read_text())
        entries[0]["sha256"] = "0" * 64
        path.write_text(json.dumps(entries))
        self.assertBlocked(self.gate(), "not the file that was uploaded")

    def test_evidence_signed_by_an_unauthorised_key_blocks(self):
        self.assertBlocked(self.gate(native_fingerprints={"authenticode": {"CD" * 16}, "apk-v2-v3": {"CD" * 16}}), "not an authorised")

    def test_the_legacy_release_manifest_missing_blocks(self):
        github = self.github()
        github.assets = [a for a in github.assets if a["name"] != A.LEGACY_MANIFEST]
        self.assertBlocked(self.gate(github), f"{A.LEGACY_MANIFEST} is not in the release")

    def test_the_gate_records_exactly_what_it_verified(self):
        out = self.work / "verified.json"
        code, lines = self.gate(verified_out=out)
        self.assertEqual(code, 0, "\n".join(lines))
        data = json.loads(out.read_text())
        self.assertEqual(set(data["releaseAssets"]), {a["name"] for a in self.github().assets})
        self.assertEqual(set(data["attested"]), set(data["releaseAssets"]))

    def test_an_expired_production_key_blocks(self):
        keyring = {"keys": [{"id": "w", "purpose": "windows", "environment": "production", "status": "active", "notAfter": "2026-05-01"}]}
        self.assertBlocked(self.gate(keyring=keyring), "expired")

    def test_a_key_near_expiry_only_warns(self):
        keyring = {"keys": [{"id": "w", "purpose": "windows", "environment": "production", "status": "active", "notAfter": "2026-06-20"}]}
        code, lines = self.gate(keyring=keyring)
        self.assertEqual(code, 0)
        self.assertTrue(any(l.startswith("::warning::") and "expires in" in l for l in lines))

    def test_report_mode_reports_everything_and_blocks_nothing(self):
        github = self.github()
        github.bundles.clear()
        github.assets = [a for a in github.assets if a["name"] != "SHA256SUMS.asc"]
        code, lines = self.gate(github, mode="report")
        self.assertEqual(code, 0)
        self.assertTrue(any("no attestation" in l for l in lines))
        self.assertTrue(any("SHA256SUMS.asc" in l for l in lines))
        self.assertFalse(any(l.startswith("::error::") for l in lines))

    def test_missing_signature_material_never_crashes_the_gate(self):
        github = self.github()
        github.assets = [a for a in github.assets if a["name"] in ("otzaria-1.0-windows.exe",)]
        code, lines = self.gate(github)
        self.assertEqual(code, 1)

    def test_malformed_records_are_an_error_not_a_pass(self):
        (self.work / "records" / "r1" / A.RECORD_FILE).write_text("{}")
        with self.assertRaises(SigningError):
            self.gate()


if __name__ == "__main__":
    unittest.main()
