"""Thin wrapper over the `gh` CLI for the release gate (kept separate so tests use a fake)."""
from __future__ import annotations

import json
import subprocess
import time
from pathlib import Path
from typing import Sequence

from ..common.provider import SigningError
from .attestation import bundles_from_api_response, parse_paginated


class GitHub:
    def __init__(self, repository: str, release_id: str, retry_budget: float = 120.0, retry_delay: float = 10.0,
                 sleep=time.sleep):
        self.repository = repository
        self.release_id = release_id
        # One shared budget for ALL attestation lookups of a release: a freshly created attestation can
        # take a moment to be listed, but a missing one (or a repository without the feature) must not
        # cost minutes per asset.
        self._retry_left = retry_budget
        self._retry_delay = retry_delay
        self._sleep = sleep

    def _gh(self, args: Sequence[str], check: bool = True) -> subprocess.CompletedProcess:
        return subprocess.run(["gh", *args], capture_output=True, check=False)

    def release(self) -> dict:
        result = self._gh(["api", f"repos/{self.repository}/releases/{self.release_id}"])
        if result.returncode != 0:
            raise SigningError("cannot read the release: " + result.stderr.decode("utf-8", "replace").strip())
        return json.loads(result.stdout.decode("utf-8"))

    def list_assets(self) -> list[dict]:
        result = self._gh(["api", "--paginate", f"repos/{self.repository}/releases/{self.release_id}/assets?per_page=100", "--jq", ".[]"])
        if result.returncode != 0:
            raise SigningError("cannot list the draft assets: " + result.stderr.decode("utf-8", "replace").strip())
        return [json.loads(line) for line in result.stdout.decode("utf-8").splitlines() if line.strip()]

    def download_asset(self, asset: dict, destination: Path) -> None:
        result = self._gh(["api", "-H", "Accept: application/octet-stream", f"repos/{self.repository}/releases/assets/{asset['id']}"])
        if result.returncode != 0:
            raise SigningError(f"cannot download {asset['name']}: " + result.stderr.decode("utf-8", "replace").strip())
        destination.write_bytes(result.stdout)

    def _attestation_pages(self, sha256: str) -> tuple[list[dict], bool]:
        """(bundles over every page, call succeeded). `gh api --paginate` follows the Link header, so
        more than one page of attestations for a digest (several workflows attesting the same file) is
        not silently cut off."""
        result = self._gh(["api", "--paginate", f"repos/{self.repository}/attestations/sha256:{sha256}?per_page=100"])
        if result.returncode != 0:
            return [], False
        try:
            pages = parse_paginated(result.stdout.decode("utf-8", "replace"))
        except ValueError:
            return [], False
        bundles: list[dict] = []
        for page in pages:
            bundles += bundles_from_api_response(page)  # type: ignore[arg-type]
        return bundles, True

    def attestations(self, sha256: str) -> list[dict]:
        """Sigstore bundles for a digest, retrying only while the shared budget lasts (a bundle that
        is not listed yet, or a transient API error). A 404 for a missing attestation costs one try."""
        while True:
            bundles, ok = self._attestation_pages(sha256)
            if bundles:
                return bundles
            if self._retry_left < self._retry_delay:
                return []
            self._retry_left -= self._retry_delay
            self._sleep(self._retry_delay)
