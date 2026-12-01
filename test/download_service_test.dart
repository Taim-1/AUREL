import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aurel/data/models/track.dart';
import 'package:aurel/data/services/download_service.dart';

void main() {
  group('download-first storage policy', () {
    test('rejects a URL without an approved provider and permission', () async {
      final sandbox = await Directory.systemTemp.createTemp(
        'aurel-stream-only-',
      );
      addTearDown(() => sandbox.delete(recursive: true));
      final documents = Directory('${sandbox.path}/documents');
      await documents.create(recursive: true);
      final service = DownloadService(
        documentsDirectoryProvider: () async => documents,
      );
      const track = Track(
        id: 'stream-only-test',
        title: 'Test recording',
        artist: 'AUREL Test',
        streamUrl: 'https://audio.example/track.mp3',
        downloadUrl: 'https://audio.example/track.mp3',
        downloadAllowed: true,
      );

      await expectLater(
        service.download(track),
        throwsA(isA<DownloadException>()),
      );
      expect(
        await Directory('${documents.path}/AUREL Downloads').exists(),
        isFalse,
      );
    });

    test(
      'downloads an approved recording and keeps it in private storage',
      () async {
        final sandbox = await Directory.systemTemp.createTemp(
          'aurel-download-success-',
        );
        addTearDown(() => sandbox.delete(recursive: true));
        final documents = Directory('${sandbox.path}/documents');
        await documents.create(recursive: true);

        final adapter = _AudioRedirectAdapter();
        final dio = Dio()..httpClientAdapter = adapter;
        addTearDown(() => dio.close(force: true));

        const track = Track(
          id: 'internet-archive-download-test',
          title: 'Test recording',
          artist: 'AUREL Test',
          providerId: 'internet_archive',
          sourceUrl: 'https://archive.org/details/test-recording',
          streamUrl: 'https://archive.org/download/test-recording/test.ogg',
          downloadUrl: 'https://archive.org/download/test-recording/test.ogg',
          licenseName: 'CC BY-SA 4.0',
          licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0/',
          downloadAllowed: true,
          playbackHeaders: {'x-api-key': 'temporary-key'},
        );

        final service = DownloadService(
          dio: dio,
          documentsDirectoryProvider: () async => documents,
        );
        final saved = await service.download(track);

        expect(saved.isDownloaded, isTrue);
        expect(saved.isLocal, isTrue);
        expect(saved.canPlay, isTrue);
        expect(saved.localPath, contains('AUREL Downloads'));
        expect(await File(saved.localPath!).exists(), isTrue);
        expect(adapter.requests, hasLength(2));
        expect(adapter.requests.first.headers['x-api-key'], 'temporary-key');
        expect(adapter.requests.last.headers['x-api-key'], isNull);
      },
    );

    test(
      'rejects partial HTTP responses and removes incomplete audio',
      () async {
        final sandbox = await Directory.systemTemp.createTemp(
          'aurel-download-partial-response-',
        );
        addTearDown(() => sandbox.delete(recursive: true));
        final documents = Directory('${sandbox.path}/documents');
        await documents.create(recursive: true);

        final adapter = _AudioRedirectAdapter(finalStatusCode: 206);
        final dio = Dio()..httpClientAdapter = adapter;
        addTearDown(() => dio.close(force: true));

        const track = Track(
          id: 'internet-archive-partial-response',
          title: 'Partial response',
          artist: 'AUREL Test',
          providerId: 'internet_archive',
          sourceUrl: 'https://archive.org/details/test-recording',
          streamUrl: 'https://archive.org/download/test-recording/test.ogg',
          downloadUrl: 'https://archive.org/download/test-recording/test.ogg',
          licenseName: 'CC BY 4.0',
          licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
          downloadAllowed: true,
        );
        final service = DownloadService(
          dio: dio,
          documentsDirectoryProvider: () async => documents,
        );

        await expectLater(
          service.download(track),
          throwsA(isA<DownloadException>()),
        );

        expect(adapter.requests, hasLength(2));
        final files = Directory('${documents.path}/AUREL Downloads');
        expect(await files.list().toList(), isEmpty);
      },
    );

    test(
      'rejects a response smaller than its declared content length',
      () async {
        final sandbox = await Directory.systemTemp.createTemp(
          'aurel-download-truncated-response-',
        );
        addTearDown(() => sandbox.delete(recursive: true));
        final documents = Directory('${sandbox.path}/documents');
        await documents.create(recursive: true);

        final adapter = _AudioRedirectAdapter(declaredContentLength: '4096');
        final dio = Dio()..httpClientAdapter = adapter;
        addTearDown(() => dio.close(force: true));

        const track = Track(
          id: 'internet-archive-truncated-response',
          title: 'Truncated response',
          artist: 'AUREL Test',
          providerId: 'internet_archive',
          sourceUrl: 'https://archive.org/details/test-recording',
          streamUrl: 'https://archive.org/download/test-recording/test.ogg',
          downloadUrl: 'https://archive.org/download/test-recording/test.ogg',
          licenseName: 'CC BY 4.0',
          licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
          downloadAllowed: true,
        );
        final service = DownloadService(
          dio: dio,
          documentsDirectoryProvider: () async => documents,
        );

        await expectLater(
          service.download(track),
          throwsA(isA<DownloadException>()),
        );

        final files = Directory('${documents.path}/AUREL Downloads');
        expect(await files.list().toList(), isEmpty);
      },
    );

    test(
      'rejects HTTPS redirects to unrelated hosts and removes partial audio',
      () async {
        final sandbox = await Directory.systemTemp.createTemp(
          'aurel-download-untrusted-redirect-',
        );
        addTearDown(() => sandbox.delete(recursive: true));
        final documents = Directory('${sandbox.path}/documents');
        await documents.create(recursive: true);

        final adapter = _AudioRedirectAdapter(
          redirectLocation: 'https://cdn.audio.example/track.mp3',
        );
        final dio = Dio()..httpClientAdapter = adapter;
        addTearDown(() => dio.close(force: true));

        const track = Track(
          id: 'internet-archive-untrusted-redirect',
          title: 'Test recording',
          artist: 'AUREL Test',
          providerId: 'internet_archive',
          sourceUrl: 'https://archive.org/details/test-recording',
          streamUrl: 'https://archive.org/download/test-recording/test.mp3',
          downloadUrl: 'https://archive.org/download/test-recording/test.mp3',
          licenseName: 'CC BY 4.0',
          licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
          downloadAllowed: true,
        );

        final service = DownloadService(
          dio: dio,
          documentsDirectoryProvider: () async => documents,
        );

        await expectLater(
          service.download(track),
          throwsA(isA<DownloadException>()),
        );

        expect(adapter.requests, hasLength(1));
        final files = Directory('${documents.path}/AUREL Downloads');
        expect(await files.exists(), isTrue);
        expect(await files.list().toList(), isEmpty);
      },
    );

    test('removes only the legacy AUREL-managed download folder', () async {
      final sandbox = await Directory.systemTemp.createTemp(
        'aurel-legacy-cleanup-',
      );
      addTearDown(() => sandbox.delete(recursive: true));
      final documents = Directory('${sandbox.path}/documents');
      final managed = Directory('${documents.path}/AUREL Downloads');
      final userMusic = Directory('${sandbox.path}/Music');
      await managed.create(recursive: true);
      await userMusic.create(recursive: true);
      await File('${managed.path}/legacy.mp3').writeAsString('legacy');
      final userFile = File('${userMusic.path}/user-owned.mp3');
      await userFile.writeAsString('user file');

      final service = DownloadService(
        documentsDirectoryProvider: () async => documents,
      );
      await service.clearManagedDownloads();

      expect(await managed.exists(), isFalse);
      expect(await userFile.exists(), isTrue);
    });
  });

  group('audioFileExtensionFromUrl', () {
    test('keeps supported audio formats', () {
      expect(
        audioFileExtensionFromUrl(
          'https://archive.example/audio/recording.FLAC?download=1',
        ),
        'flac',
      );
      expect(
        audioFileExtensionFromUrl('https://cdn.example/music/song.m4a'),
        'm4a',
      );
      expect(audioFileExtensionFromUrl('https://cdn.example/song.ogg'), 'ogg');
    });

    test('uses MP3 fallback for extensionless and unknown URLs', () {
      expect(audioFileExtensionFromUrl('https://audio.example/stream'), 'mp3');
      expect(audioFileExtensionFromUrl('https://cdn.example/file.exe'), 'mp3');
    });
  });

  group('restored AUREL download validation', () {
    test('keeps only valid audio files inside AUREL private storage', () async {
      final sandbox = await Directory.systemTemp.createTemp(
        'aurel-download-validation-',
      );
      addTearDown(() => sandbox.delete(recursive: true));

      final documents = Directory(
        '${sandbox.path}${Platform.pathSeparator}app-documents',
      );
      final downloadDirectory = Directory(
        '${documents.path}${Platform.pathSeparator}AUREL Downloads',
      );
      final externalDirectory = Directory(
        '${sandbox.path}${Platform.pathSeparator}Music',
      );
      await downloadDirectory.create(recursive: true);
      await externalDirectory.create(recursive: true);

      final validFile = File(
        '${downloadDirectory.path}${Platform.pathSeparator}valid.mp3',
      );
      final invalidFile = File(
        '${downloadDirectory.path}${Platform.pathSeparator}invalid.mp3',
      );
      final externalFile = File(
        '${externalDirectory.path}${Platform.pathSeparator}outside.mp3',
      );

      final mp3Header = List<int>.filled(64, 0);
      mp3Header.setRange(0, 3, [0x49, 0x44, 0x33]);
      await validFile.writeAsBytes(mp3Header);
      await invalidFile.writeAsString('<html>not an audio file</html>');
      await externalFile.writeAsBytes(mp3Header);

      final externalLink = Link(
        '${downloadDirectory.path}${Platform.pathSeparator}external-link.mp3',
      );
      await externalLink.create(externalFile.path);

      Track saved(String id, String localPath) => Track(
        id: id,
        title: id,
        artist: 'AUREL Artist',
        providerId: 'wikimedia_commons',
        providerName: 'Wikimedia Commons',
        streamUrl:
            'https://upload.wikimedia.org/wikipedia/commons/a/a0/$id.ogg',
        downloadUrl:
            'https://upload.wikimedia.org/wikipedia/commons/a/a0/$id.ogg',
        downloadAllowed: true,
        sourceUrl: 'https://commons.wikimedia.org/wiki/File:$id.ogg',
        licenseName: 'CC BY-SA 4.0',
        licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0/',
        isDownloaded: true,
        localPath: localPath,
      );

      final service = DownloadService(
        documentsDirectoryProvider: () async => documents,
      );
      final restored = await service.validateSavedDownloads([
        saved('valid', validFile.path),
        saved('invalid-signature', invalidFile.path),
        saved('external-path', externalFile.path),
        saved('external-link', externalLink.path),
        saved(
          'missing',
          '${downloadDirectory.path}${Platform.pathSeparator}missing.mp3',
        ),
        saved('content-uri', 'content://media/external/audio/media/42'),
      ]);

      expect(restored.map((track) => track.id).toList(), ['valid']);
      expect(restored.single.isLocal, isTrue);
      expect(restored.single.canPlay, isTrue);
      expect(restored.single.localPath, validFile.resolveSymbolicLinksSync());
    });
  });

  group('AUREL downloads directory validation', () {
    test('accepts files inside the private AUREL downloads folder', () {
      expect(
        isWithinAurelDownloadsDirectory(
          '/data/user/0/com.aurel.aurel/files/AUREL Downloads/song.mp3',
          '/data/user/0/com.aurel.aurel/files/AUREL Downloads',
        ),
        isTrue,
      );
    });

    test('rejects music folders outside AUREL private storage', () {
      expect(
        isWithinAurelDownloadsDirectory(
          '/storage/emulated/0/Music/song.mp3',
          '/data/user/0/com.aurel.aurel/files/AUREL Downloads',
        ),
        isFalse,
      );
    });

    test('rejects sibling directories that only share the folder name', () {
      expect(
        isWithinAurelDownloadsDirectory(
          '/data/user/0/com.aurel.aurel/files/AUREL Downloads-backup/song.mp3',
          '/data/user/0/com.aurel.aurel/files/AUREL Downloads',
        ),
        isFalse,
      );
    });

    test('rejects the downloads directory itself instead of a file', () {
      expect(
        isWithinAurelDownloadsDirectory(
          '/data/user/0/com.aurel.aurel/files/AUREL Downloads',
          '/data/user/0/com.aurel.aurel/files/AUREL Downloads',
        ),
        isFalse,
      );
    });

    test('rejects path traversal outside the downloads directory', () {
      expect(
        isWithinAurelDownloadsDirectory(
          '/data/user/0/com.aurel.aurel/files/Music/song.mp3',
          '/data/user/0/com.aurel.aurel/files/AUREL Downloads/../AUREL Downloads',
        ),
        isFalse,
      );
    });
  });

  group('download URL security', () {
    test('accepts HTTPS final URLs with a host', () {
      expect(
        isSecureDownloadUri(Uri.parse('https://cdn.example/audio.mp3')),
        isTrue,
      );
    });

    test('rejects HTTP, hostless and non-web final URLs', () {
      expect(
        isSecureDownloadUri(Uri.parse('http://cdn.example/audio.mp3')),
        isFalse,
      );
      expect(isSecureDownloadUri(Uri.parse('file:///audio.mp3')), isFalse);
      expect(isSecureDownloadUri(Uri.parse('https:///audio.mp3')), isFalse);
      expect(
        isSecureDownloadUri(
          Uri.parse('https://user:password@cdn.example/audio.mp3'),
        ),
        isFalse,
      );
    });

    test('resolves relative HTTPS redirects safely', () {
      expect(
        resolveSecureDownloadRedirect(
          Uri.parse('https://source.example/audio/song.mp3'),
          '../files/song.mp3',
        ).toString(),
        'https://source.example/files/song.mp3',
      );
    });

    test('rejects HTTP, credential-bearing and empty redirect targets', () {
      final source = Uri.parse('https://source.example/audio.mp3');
      expect(
        () => resolveSecureDownloadRedirect(
          source,
          'http://insecure.example/audio.mp3',
        ),
        throwsA(isA<DownloadException>()),
      );
      expect(
        () => resolveSecureDownloadRedirect(
          source,
          'https://user:pass@cdn.example/audio.mp3',
        ),
        throwsA(isA<DownloadException>()),
      );
      expect(
        () => resolveSecureDownloadRedirect(source, ' '),
        throwsA(isA<DownloadException>()),
      );
    });
  });

  group('provider download host validation', () {
    const internetArchiveTrack = Track(
      id: 'ia-host-check',
      title: 'Internet Archive audio',
      artist: 'AUREL Test',
      providerId: 'internet_archive',
    );
    const commonsTrack = Track(
      id: 'commons-host-check',
      title: 'Commons audio',
      artist: 'AUREL Test',
      providerId: 'wikimedia_commons',
    );

    test('allows approved provider delivery hosts only', () {
      expect(
        isAllowedProviderDownloadUri(
          internetArchiveTrack,
          Uri.parse('https://archive.org/download/item/audio.mp3'),
        ),
        isTrue,
      );
      expect(
        isAllowedProviderDownloadUri(
          internetArchiveTrack,
          Uri.parse('https://ia800.us.archive.org/download/item/audio.mp3'),
        ),
        isTrue,
      );
      expect(
        isAllowedProviderDownloadUri(
          commonsTrack,
          Uri.parse('https://upload.wikimedia.org/wikipedia/commons/audio.ogg'),
        ),
        isTrue,
      );
    });

    test(
      'rejects unrelated hosts, lookalike domains and nonstandard ports',
      () {
        for (final url in [
          'https://cdn.audio.example/audio.mp3',
          'https://archive.org.attacker.example/audio.mp3',
          'https://archive.org:8443/download/item/audio.mp3',
          'http://archive.org/download/item/audio.mp3',
        ]) {
          expect(
            isAllowedProviderDownloadUri(internetArchiveTrack, Uri.parse(url)),
            isFalse,
            reason: url,
          );
        }

        expect(
          isAllowedProviderDownloadUri(
            commonsTrack,
            Uri.parse('https://cdn.audio.example/audio.ogg'),
          ),
          isFalse,
        );
      },
    );

    test('unknown providers cannot download from arbitrary HTTPS hosts', () {
      const unknownTrack = Track(
        id: 'unknown-host-check',
        title: 'Unknown source',
        artist: 'AUREL Test',
        providerId: 'unknown',
      );

      expect(
        isAllowedProviderDownloadUri(
          unknownTrack,
          Uri.parse('https://archive.org/download/item/audio.mp3'),
        ),
        isFalse,
      );
    });
  });

  group('download response validation', () {
    test('allows audio and generic binary content types', () {
      expect(isAllowedAudioContentType('audio/mpeg'), isTrue);
      expect(isAllowedAudioContentType('audio/mp4; codecs=mp4a'), isTrue);
      expect(isAllowedAudioContentType('application/octet-stream'), isTrue);
      expect(isAllowedAudioContentType(null), isTrue);
    });

    test('rejects explicit non-audio responses', () {
      expect(isAllowedAudioContentType('text/html; charset=utf-8'), isFalse);
      expect(isAllowedAudioContentType('application/json'), isFalse);
      expect(isAllowedAudioContentType('text/plain'), isFalse);
      expect(isAllowedAudioContentType('video/mp4'), isFalse);
    });

    test('recognizes supported audio file signatures', () {
      expect(
        audioFileExtensionFromSignature([0x49, 0x44, 0x33, 0x04, 0x00, 0x00]),
        'mp3',
      );
      expect(audioFileExtensionFromSignature([0x66, 0x4C, 0x61, 0x43]), 'flac');
      expect(
        audioFileExtensionFromSignature([0x4F, 0x67, 0x67, 0x53, 0x00]),
        'ogg',
      );
      expect(
        audioFileExtensionFromSignature([
          0x52,
          0x49,
          0x46,
          0x46,
          0,
          0,
          0,
          0,
          0x57,
          0x41,
          0x56,
          0x45,
        ]),
        'wav',
      );
      expect(
        audioFileExtensionFromSignature([0, 0, 0, 24, 0x66, 0x74, 0x79, 0x70]),
        'm4a',
      );
      expect(audioFileExtensionFromSignature('<html>'.codeUnits), isNull);
      expect(
        audioFileExtensionFromSignature('{"error":true}'.codeUnits),
        isNull,
      );
    });

    test('recognizes MPEG and AAC frame headers', () {
      expect(audioFileExtensionFromSignature([0xFF, 0xFB, 0x90, 0x64]), 'mp3');
      expect(audioFileExtensionFromSignature([0xFF, 0xF1, 0x50, 0x80]), 'aac');
    });
  });

  group('AUREL-managed deletion boundaries', () {
    test(
      'never deletes a file outside the private downloads directory',
      () async {
        final sandbox = await Directory.systemTemp.createTemp(
          'aurel-download-delete-',
        );
        addTearDown(() => sandbox.delete(recursive: true));

        final documents = Directory(
          '${sandbox.path}${Platform.pathSeparator}app-documents',
        );
        final downloads = Directory(
          '${documents.path}${Platform.pathSeparator}AUREL Downloads',
        );
        final music = Directory(
          '${sandbox.path}${Platform.pathSeparator}Music',
        );
        await downloads.create(recursive: true);
        await music.create(recursive: true);

        final outsideFile = File(
          '${music.path}${Platform.pathSeparator}keep.mp3',
        );
        await outsideFile.writeAsBytes([0x49, 0x44, 0x33, 0x04, 0x00, 0x00]);

        final service = DownloadService(
          documentsDirectoryProvider: () async => documents,
        );
        const untrustedRecord = Track(
          id: 'outside-file',
          title: 'Outside file',
          artist: 'Untrusted metadata',
          isDownloaded: true,
          localPath: null,
        );
        final forgedPath = untrustedRecord.copyWith(
          isDownloaded: true,
          localPath: outsideFile.path,
        );

        await service.delete(forgedPath);

        expect(await outsideFile.exists(), isTrue);
      },
    );

    test('deletes an owned AUREL file using its canonical path', () async {
      final sandbox = await Directory.systemTemp.createTemp(
        'aurel-download-delete-owned-',
      );
      addTearDown(() => sandbox.delete(recursive: true));

      final documents = Directory(
        '${sandbox.path}${Platform.pathSeparator}app-documents',
      );
      final downloads = Directory(
        '${documents.path}${Platform.pathSeparator}AUREL Downloads',
      );
      await downloads.create(recursive: true);

      final ownedFile = File(
        '${downloads.path}${Platform.pathSeparator}owned.mp3',
      );
      await ownedFile.writeAsBytes([0x49, 0x44, 0x33, 0x04, 0x00, 0x00]);

      final service = DownloadService(
        documentsDirectoryProvider: () async => documents,
      );
      final ownedTrack = Track(
        id: 'owned-file',
        title: 'Owned file',
        artist: 'AUREL',
        isDownloaded: true,
        localPath: ownedFile.path,
      );

      await service.delete(ownedTrack);

      expect(await ownedFile.exists(), isFalse);
    });
  });
}

class _AudioRedirectAdapter implements HttpClientAdapter {
  _AudioRedirectAdapter({
    this.redirectLocation =
        'https://ia800.us.archive.org/download/test-recording/test.ogg',
    this.finalStatusCode = 200,
    this.declaredContentLength,
  });

  final String redirectLocation;
  final int finalStatusCode;
  final String? declaredContentLength;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (options.uri.host == 'archive.org') {
      return ResponseBody.fromBytes(
        const <int>[],
        302,
        headers: {
          'location': [redirectLocation],
        },
      );
    }

    final signature = List<int>.filled(64, 0)
      ..setRange(0, 3, const [0x49, 0x44, 0x33]);
    return ResponseBody.fromBytes(
      signature,
      finalStatusCode,
      headers: {
        Headers.contentTypeHeader: ['audio/mpeg'],
        Headers.contentLengthHeader: [
          declaredContentLength ?? signature.length.toString(),
        ],
        if (finalStatusCode == 206) 'content-range': ['bytes 0-63/4096'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
