import 'dart:io';

import 'package:dio/dio.dart';
import 'package:path_provider/path_provider.dart';

import '../models/track.dart';

class DownloadService {
  DownloadService({
    Dio? dio,
    Future<Directory> Function()? documentsDirectoryProvider,
  }) : _dio = dio ?? Dio(),
       _documentsDirectoryProvider =
           documentsDirectoryProvider ?? getApplicationDocumentsDirectory;

  final Dio _dio;
  final Future<Directory> Function() _documentsDirectoryProvider;

  /// Saves only a source that has already passed the item-level download
  /// policy. Redirects are followed manually so HTTPS is enforced at every
  /// hop and partial/error responses never enter the offline library.
  Future<Track> download(
    Track track, {
    CancelToken? cancelToken,
    void Function(int received, int total)? onProgress,
  }) async {
    if (cancelToken?.isCancelled ?? false) {
      throw const DownloadException('Download cancelled.');
    }
    if (!track.canDownloadDirectly) {
      throw const DownloadException(
        'This recording does not pass AUREL’s source and licence checks.',
      );
    }

    final initialUri = Uri.tryParse(track.downloadUrl.trim());
    if (initialUri == null ||
        !isAllowedProviderDownloadUri(track, initialUri)) {
      throw const DownloadException(
        'The download URL is not hosted by this recording’s approved provider.',
      );
    }

    final root = await _documentsDirectoryProvider();
    final directory = Directory(
      '${root.path}${Platform.pathSeparator}AUREL Downloads',
    );
    await directory.create(recursive: true);
    final resolvedDirectory = await directory.resolveSymbolicLinks();
    final timestamp = DateTime.now().microsecondsSinceEpoch;
    final safeId = track.id
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_')
        .replaceAll(RegExp(r'^\.+'), '')
        .trim();
    final fileStem = 'aurel_${safeId.isEmpty ? 'track' : safeId}_$timestamp';
    final temporaryFile = File(
      '$resolvedDirectory${Platform.pathSeparator}.$fileStem.part',
    );

    var currentUri = initialUri;
    try {
      Response<dynamic>? response;
      for (var redirectCount = 0; redirectCount <= 5; redirectCount++) {
        if (cancelToken?.isCancelled ?? false) {
          throw const DownloadException('Download cancelled.');
        }
        if (!isAllowedProviderDownloadUri(track, currentUri)) {
          throw const DownloadException(
            'The download server redirected outside the approved provider.',
          );
        }

        if (await temporaryFile.exists()) {
          await temporaryFile.delete();
        }

        response = await _dio.download(
          currentUri.toString(),
          temporaryFile.path,
          cancelToken: cancelToken,
          deleteOnError: true,
          onReceiveProgress: onProgress,
          options: Options(
            followRedirects: false,
            receiveTimeout: const Duration(minutes: 5),
            sendTimeout: const Duration(seconds: 30),
            // Never forward source credentials to a different redirect host.
            headers: currentUri.host.toLowerCase() ==
                    initialUri.host.toLowerCase()
                ? track.playbackHeaders
                : const <String, String>{},
            validateStatus: (status) => status != null && status < 500,
          ),
        );

        final status = response.statusCode ?? 0;
        if (status == HttpStatus.ok) break;
        if (status == HttpStatus.partialContent) {
          throw const DownloadException(
            'The source returned only part of the recording.',
          );
        }

        const redirects = {301, 302, 303, 307, 308};
        if (!redirects.contains(status)) {
          throw DownloadException(
            'The source refused the download (HTTP $status).',
          );
        }
        if (redirectCount == 5) {
          throw const DownloadException(
            'The download source redirected too many times.',
          );
        }

        final location = response.headers.value('location');
        currentUri = resolveSecureDownloadRedirect(currentUri, location);
        if (!isAllowedProviderDownloadUri(track, currentUri)) {
          throw const DownloadException(
            'The download server redirected outside the approved provider.',
          );
        }
      }

      if (response == null ||
          response.statusCode == null ||
          response.statusCode! < 200 ||
          response.statusCode! >= 300) {
        throw const DownloadException('The download did not complete.');
      }

      if (cancelToken?.isCancelled ?? false) {
        throw const DownloadException('Download cancelled.');
      }

      final contentType = response.headers.value('content-type');
      if (!isAllowedAudioContentType(contentType)) {
        throw const DownloadException(
          'The source did not return an audio file.',
        );
      }
      if (!await temporaryFile.exists() || await temporaryFile.length() < 4) {
        throw const DownloadException('The downloaded audio file is empty.');
      }

      final actualLength = await temporaryFile.length();
      final expectedLength = int.tryParse(
        response.headers.value(Headers.contentLengthHeader) ?? '',
      );
      final contentEncoding = (response.headers.value('content-encoding') ?? '')
          .trim()
          .toLowerCase();
      if (expectedLength != null &&
          expectedLength > 0 &&
          (contentEncoding.isEmpty || contentEncoding == 'identity') &&
          actualLength != expectedLength) {
        throw const DownloadException(
          'The downloaded recording is incomplete.',
        );
      }

      final handle = await temporaryFile.open();
      late final List<int> header;
      try {
        header = await handle.read(64);
      } finally {
        await handle.close();
      }
      final extension = audioFileExtensionFromSignature(header);
      if (extension == null) {
        throw const DownloadException(
          'The downloaded content is not a supported audio recording.',
        );
      }

      final destination = File(
        '$resolvedDirectory${Platform.pathSeparator}$fileStem.$extension',
      );
      final savedFile = await temporaryFile.rename(destination.path);
      final canonicalPath = await savedFile.resolveSymbolicLinks();
      if (!isWithinAurelDownloadsDirectory(
        canonicalPath,
        resolvedDirectory,
      )) {
        await File(canonicalPath).delete();
        throw const DownloadException(
          'The downloaded file could not be stored in AUREL private storage.',
        );
      }

      return track.copyWith(
        isDownloaded: true,
        localPath: canonicalPath,
      );
    } catch (error) {
      if (await temporaryFile.exists()) {
        try {
          await temporaryFile.delete();
        } on FileSystemException {
          // A concurrent cancellation or cleanup may already have removed it.
        }
      }
      if (error is DownloadException) rethrow;
      if (error is DioException) {
        if (error.type == DioExceptionType.cancel ||
            (cancelToken?.isCancelled ?? false)) {
          throw const DownloadException('Download cancelled.');
        }
        final status = error.response?.statusCode;
        throw DownloadException(
          status == null
              ? 'The download failed. Check your connection and try again.'
              : 'The download source returned HTTP $status.',
        );
      }
      rethrow;
    }
  }

  /// Removes only the private folder used by older AUREL offline downloads.
  Future<void> clearManagedDownloads() async {
    final root = await _documentsDirectoryProvider();
    final directory = Directory(
      '${root.path}${Platform.pathSeparator}AUREL Downloads',
    );
    if (await directory.exists()) {
      await directory.delete(recursive: true);
    }
  }

  Future<List<Track>> validateSavedDownloads(Iterable<Track> tracks) async {
    final root = await _documentsDirectoryProvider();
    final directory = Directory(
      '${root.path}${Platform.pathSeparator}AUREL Downloads',
    );
    if (!await directory.exists()) return const [];

    final resolvedDirectory = await directory.resolveSymbolicLinks();
    final validTracks = <Track>[];

    for (final track in tracks) {
      if (!track.isDownloaded ||
          !track.hasLocalPlaybackUri ||
          !track.canDownloadDirectly) {
        continue;
      }

      final rawPath = track.localPath?.trim() ?? '';
      if (rawPath.isEmpty) continue;

      final uri = Uri.tryParse(rawPath);
      if (uri == null) continue;

      final candidate = uri.scheme == 'file'
          ? File.fromUri(uri)
          : uri.scheme.isEmpty
          ? File(rawPath)
          : null;
      if (candidate == null) continue;

      try {
        final resolvedPath = await candidate.resolveSymbolicLinks();
        if (!isWithinAurelDownloadsDirectory(resolvedPath, resolvedDirectory)) {
          continue;
        }

        final file = File(resolvedPath);
        if (!await file.exists() || await file.length() == 0) continue;

        final handle = await file.open();
        late final List<int> header;
        try {
          header = await handle.read(64);
        } finally {
          await handle.close();
        }

        if (audioFileExtensionFromSignature(header) == null) continue;

        validTracks.add(
          track.copyWith(isDownloaded: true, localPath: resolvedPath),
        );
      } on FileSystemException {
        continue;
      } on FormatException {
        continue;
      }
    }

    return List.unmodifiable(validTracks);
  }

  Future<void> delete(Track track) async {
    final path = track.localPath?.trim();
    if (path == null || path.isEmpty || !track.isDownloaded) return;

    final uri = Uri.tryParse(path);
    if (uri == null) return;
    final file = uri.scheme == 'file'
        ? File.fromUri(uri)
        : uri.scheme.isEmpty
        ? File(path)
        : null;
    if (file == null || !await file.exists()) return;

    final root = await _documentsDirectoryProvider();
    final downloadsDirectory = Directory(
      '${root.path}${Platform.pathSeparator}AUREL Downloads',
    );
    if (!await downloadsDirectory.exists()) return;

    try {
      final resolvedDirectory = await downloadsDirectory.resolveSymbolicLinks();
      final resolvedFile = await file.resolveSymbolicLinks();
      if (!isWithinAurelDownloadsDirectory(resolvedFile, resolvedDirectory)) {
        return;
      }

      await File(resolvedFile).delete();
    } on FileSystemException {
      // The file may have been removed or replaced while the user was acting.
    }
  }
}

bool isWithinAurelDownloadsDirectory(
  String candidateFilePath,
  String downloadsDirectoryPath,
) {
  final separator = Platform.pathSeparator;
  final directory = Directory(downloadsDirectoryPath).absolute.path;
  final candidate = File(candidateFilePath).absolute.path;
  final prefix = directory.endsWith(separator)
      ? directory
      : '$directory$separator';
  return candidate.startsWith(prefix) && candidate.length > prefix.length;
}

/// Reject explicit non-audio responses while allowing generic binary
/// responses whose actual bytes are validated below.
bool isAllowedAudioContentType(String? contentType) {
  if (contentType == null || contentType.trim().isEmpty) return true;
  final mime = contentType.split(';').first.trim().toLowerCase();
  return mime.startsWith('audio/') ||
      mime == 'application/octet-stream' ||
      mime == 'application/ogg' ||
      mime == 'application/mp4' ||
      mime == 'application/x-ogg' ||
      mime == 'application/x-flac';
}

/// Returns the audio extension identified from a file's leading bytes.
/// Null means the content is not a supported audio format.
String? audioFileExtensionFromSignature(List<int> bytes) {
  if (bytes.length >= 4 &&
      bytes[0] == 0x66 &&
      bytes[1] == 0x4C &&
      bytes[2] == 0x61 &&
      bytes[3] == 0x43) {
    return 'flac';
  }

  if (bytes.length >= 4 &&
      bytes[0] == 0x4F &&
      bytes[1] == 0x67 &&
      bytes[2] == 0x67 &&
      bytes[3] == 0x53) {
    return 'ogg';
  }

  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x41 &&
      bytes[10] == 0x56 &&
      bytes[11] == 0x45) {
    return 'wav';
  }

  if (bytes.length >= 8 &&
      bytes[4] == 0x66 &&
      bytes[5] == 0x74 &&
      bytes[6] == 0x79 &&
      bytes[7] == 0x70) {
    return 'm4a';
  }

  if (bytes.length >= 3 &&
      bytes[0] == 0x49 &&
      bytes[1] == 0x44 &&
      bytes[2] == 0x33) {
    return 'mp3';
  }

  if (bytes.length >= 2 && bytes[0] == 0xFF) {
    final second = bytes[1];
    if ((second & 0xF6) == 0xF0) return 'aac';
    if ((second & 0xE0) == 0xE0 && ((second >> 1) & 0x03) != 0x00) {
      return 'mp3';
    }
  }

  return null;
}

/// Keeps the downloaded file extension aligned with the audio URL.
/// The final extension is corrected using the downloaded file signature.
String audioFileExtensionFromUrl(String url) {
  const supported = {'mp3', 'm4a', 'aac', 'ogg', 'opus', 'flac', 'wav'};
  final uri = Uri.tryParse(url);
  final fileName = uri == null || uri.pathSegments.isEmpty
      ? ''
      : uri.pathSegments.last;
  final dot = fileName.lastIndexOf('.');
  if (dot < 0 || dot == fileName.length - 1) return 'mp3';
  final extension = fileName.substring(dot + 1).toLowerCase();
  return supported.contains(extension) ? extension : 'mp3';
}

class DownloadException implements Exception {
  const DownloadException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Resolves a redirect target and rejects insecure or malformed destinations
/// before AUREL sends the next request.
Uri resolveSecureDownloadRedirect(Uri source, String? location) {
  final value = location?.trim() ?? '';
  if (value.isEmpty) {
    throw const DownloadException(
      'The download server returned a redirect without a destination.',
    );
  }
  final target = source.resolve(value);
  if (!isSecureDownloadUri(target) || target.userInfo.isNotEmpty) {
    throw const DownloadException(
      'The download server redirected to an insecure address.',
    );
  }
  return target;
}

/// Confirms that the final resolved download URL remains HTTPS after redirects.
bool isSecureDownloadUri(Uri uri) =>
    uri.scheme == 'https' &&
    uri.host.isNotEmpty &&
    uri.userInfo.isEmpty &&
    (!uri.hasPort || uri.port == 443);

/// Restricts every download request and redirect to the selected provider's
/// own delivery hosts. HTTPS alone is not enough: a permitted source URL must
/// not redirect AUREL to an unrelated server.
bool isAllowedProviderDownloadUri(Track track, Uri uri) {
  if (!isSecureDownloadUri(uri)) return false;

  final host = uri.host.toLowerCase();
  switch (track.providerId.toLowerCase()) {
    case 'internet_archive':
      return host == 'archive.org' ||
          host == 'www.archive.org' ||
          host.endsWith('.archive.org');
    case 'wikimedia_commons':
      return host == 'upload.wikimedia.org';
    default:
      return false;
  }
}
