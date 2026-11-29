import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;

import 'release_data.dart';
import 'trusted_release_keys.dart';

export 'release_data.dart'
    show
        ReleaseVerificationException,
        ReleaseVerificationFailure,
        ReleaseVersion,
        SignedRelease,
        VerifiedFile,
        kMaxSignedListBytes,
        parseSums;

/// Fetches a small file. Implementations must enforce [maxBytes].
typedef ReleaseFileFetcher = Future<Uint8List> Function(
  Uri url, {
  required int maxBytes,
});

/// Verifies the files of ONE GitHub release against its signed checksum list.
///
/// 1. `SHA256SUMS` and `otzaria-release-assets.json` must each carry a valid OpenPGP
///    signature from a key whose primary fingerprint is pinned ([pinnedFingerprints]);
/// 2. the signed manifest must describe this product and repository and name exactly this
///    release ([releaseTag]): signed files of an OLDER release replayed under a newer tag, and
///    a release that is not newer than [installedVersion], are refused;
/// 3. every downloaded file is hashed (streaming) and must match both signed lists, in digest
///    and size, and (when the caller says what it needs) in platform and architecture.
///
/// With no pinned key ([enforced] is false) nothing is verifiable and every check is a
/// logged no-op, which is the behaviour before the production key exists.
///
/// This library has no Flutter dependency: it is also compiled into the standalone verifier
/// (`tool/verify/otzaria_verify.dart`) that ships with the download assistants.
class ReleaseVerifier {
  ReleaseVerifier({
    required this.releaseTag,
    required List<Map<String, dynamic>> releaseAssets,
    required ReleaseFileFetcher fetch,
    Iterable<String> pinnedFingerprints = kTrustedReleaseKeyFingerprints,
    DateTime Function()? now,
    this.installedVersion,
    this.expectedRepository = kReleaseRepository,
    void Function(String message)? log,
  }) : _assets = {
         for (final a in releaseAssets)
           if (a['name'] is String && a['browser_download_url'] is String)
             a['name'] as String: a,
       },
       // ignore: prefer_initializing_formals
       _fetch = fetch,
       pinnedFingerprints = normalizePins(pinnedFingerprints),
       _now = now ?? (() => DateTime.now().toUtc()),
       _log = log ?? _silent;

  static void _silent(String message) {}

  final String releaseTag;

  /// The installed release tag/version: a release that is not strictly newer is refused
  /// ([ReleaseVerificationFailure.rollback]). `null` skips the check.
  final String? installedVersion;
  final String expectedRepository;
  final Set<String> pinnedFingerprints;
  final Map<String, Map<String, dynamic>> _assets;
  final ReleaseFileFetcher _fetch;
  final DateTime Function() _now;
  final void Function(String message) _log;

  Future<SignedRelease>? _verified;

  bool get enforced => pinnedFingerprints.isNotEmpty;

  /// Verifies the signatures (once) and returns the signed data. Safe to call repeatedly.
  Future<void> verifyRelease() async {
    if (!enforced) return;
    await (_verified ??= _verifyRelease());
  }

  /// A callback for the download code: verifies the file downloaded from [url] under the
  /// asset name that is the last path segment of that URL.
  Future<void> Function(File file) downloadVerifierFor(
    String url, {
    Iterable<String>? platforms,
    Iterable<String>? architectures,
  }) {
    final name = Uri.parse(url).pathSegments.last;
    return (file) => verifyFile(
      file,
      name,
      platforms: platforms,
      architectures: architectures,
    );
  }

  /// Checks one downloaded [file] that is the release asset [assetName]. Throws
  /// [ReleaseVerificationException]; returns the verified identity (the digest of the exact
  /// bytes that were hashed) for a verified file, or `null` when verification is not
  /// configured (no pinned key).
  Future<VerifiedFile?> verifyFile(
    File file,
    String assetName, {
    Iterable<String>? platforms,
    Iterable<String>? architectures,
  }) async {
    if (!enforced) {
      _log(
        '[Update] release signature verification is not configured; skipping $assetName',
      );
      return null;
    }
    final release = await (_verified ??= _verifyRelease());
    final expected = release.expectedFile(
      assetName,
      platforms: platforms,
      architectures: architectures,
    );
    final actual = await sha256OfFile(file);
    if (actual != expected.sha256) {
      throw ReleaseVerificationException(
        ReleaseVerificationFailure.mismatch,
        '$assetName has SHA-256 $actual, the signed list says ${expected.sha256}',
      );
    }
    final length = await file.length();
    if (length != expected.size) {
      throw ReleaseVerificationException(
        ReleaseVerificationFailure.mismatch,
        '$assetName has $length bytes, the signed manifest says ${expected.size}',
      );
    }
    return expected;
  }

  /// Downloads the small release asset [name] (at most [maxBytes]) and verifies its digest
  /// against the signed lists. Returns the verified bytes, or `null` when verification is not
  /// configured. The bytes that were hashed are the bytes returned: parse THESE, never a
  /// second download.
  Future<Uint8List?> fetchVerifiedAsset(
    String name, {
    required int maxBytes,
    Iterable<String>? platforms,
    Iterable<String>? architectures,
  }) async {
    if (!enforced) return null;
    final release = await (_verified ??= _verifyRelease());
    final expected = release.expectedFile(
      name,
      platforms: platforms,
      architectures: architectures,
    );
    final asset = _assets[name];
    if (asset == null) {
      throw ReleaseVerificationException(
        ReleaseVerificationFailure.unsigned,
        'release $releaseTag has no $name',
      );
    }
    final Uint8List bytes;
    try {
      bytes = await _fetch(
        Uri.parse(asset['browser_download_url'] as String),
        maxBytes: maxBytes,
      );
    } on ReleaseVerificationException {
      rethrow;
    } on Object catch (e) {
      throw ReleaseVerificationException(
        ReleaseVerificationFailure.network,
        'could not download $name: $e',
      );
    }
    final actual = crypto.sha256.convert(bytes).toString();
    if (actual != expected.sha256 || bytes.length != expected.size) {
      throw ReleaseVerificationException(
        ReleaseVerificationFailure.mismatch,
        '$name does not match the signed list',
      );
    }
    return bytes;
  }

  Future<SignedRelease> _verifyRelease() async {
    Future<Uint8List> get(String name, int max) async {
      final asset = _assets[name];
      if (asset == null) {
        throw ReleaseVerificationException(
          ReleaseVerificationFailure.unsigned,
          'release $releaseTag has no $name',
        );
      }
      try {
        return await _fetch(
          Uri.parse(asset['browser_download_url'] as String),
          maxBytes: max,
        );
      } on ReleaseVerificationException {
        rethrow;
      } on Object catch (e) {
        throw ReleaseVerificationException(
          ReleaseVerificationFailure.network,
          'could not download $name: $e',
        );
      }
    }

    final sums = await get(kReleaseSumsAsset, kMaxSignedListBytes);
    final sumsSig = await get(kReleaseSumsSignatureAsset, kMaxSignatureBytes);
    final keyBytes = await get(kReleaseKeyAsset, kMaxKeyBlockBytes);
    final manifest = await get(kReleaseManifestAsset, kMaxSignedListBytes);
    final manifestSig = await get(
      kReleaseManifestSignatureAsset,
      kMaxSignatureBytes,
    );

    return verifySignedRelease(
      sums: sums,
      sumsSignature: sumsSig,
      keyBlock: keyBytes,
      manifest: manifest,
      manifestSignature: manifestSig,
      pinnedFingerprints: pinnedFingerprints,
      now: _now(),
      expectedTag: releaseTag,
      installedVersion: installedVersion,
      expectedRepository: expectedRepository,
    );
  }
}

/// SHA-256 of a file, streamed (release packages are hundreds of megabytes).
Future<String> sha256OfFile(File file) async {
  final digest = await crypto.sha256.bind(file.openRead()).first;
  return digest.toString();
}

/// Default fetcher: GET with a hard size limit and a timeout, redirects followed by dart:io.
Future<Uint8List> fetchSmallFile(Uri url, {required int maxBytes}) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
  try {
    final request = await client
        .getUrl(url)
        .timeout(const Duration(seconds: 30));
    final response = await request.close().timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) {
      throw ReleaseVerificationException(
        ReleaseVerificationFailure.network,
        'HTTP ${response.statusCode} for $url',
      );
    }
    final builder = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(const Duration(seconds: 30))) {
      builder.add(chunk);
      if (builder.length > maxBytes) {
        throw ReleaseVerificationException(
          ReleaseVerificationFailure.badSignature,
          '$url is larger than $maxBytes bytes',
        );
      }
    }
    return builder.takeBytes();
  } finally {
    client.close(force: true);
  }
}
