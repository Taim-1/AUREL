import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aurel/data/models/track.dart';
import 'package:aurel/data/services/lyrics_service.dart';

void main() {
  test(
    'cancels an in-flight lyrics request and allows a fresh request',
    () async {
      final adapter = _CancellationAwareAdapter();
      final dio = Dio(
        BaseOptions(
          baseUrl: 'https://api.musixmatch.com/ws/1.1/',
          responseType: ResponseType.json,
        ),
      )..httpClientAdapter = adapter;
      addTearDown(() => dio.close(force: true));

      final storage = _MemoryLyricsKeyStorage()..value = 'test-key';
      final service = LyricsService(dio: dio, keyStorage: storage);
      await service.initialize();

      const track = Track(
        id: 'lyrics-cancellation-test',
        title: 'AUREL Test Recording',
        artist: 'AUREL Test Artist',
        durationMs: 180000,
      );

      final pending = service.fetchFor(track);
      await adapter.firstRequestStarted.future;

      final firstToken = adapter.requestTokens.single;
      expect(firstToken, isNotNull);
      expect(firstToken!.isCancelled, isFalse);

      service.cancelPendingRequests('Offline mode enabled');

      expect(firstToken.isCancelled, isTrue);
      await expectLater(
        pending,
        throwsA(
          isA<DioException>().having(
            (error) => error.type,
            'DioExceptionType',
            DioExceptionType.cancel,
          ),
        ),
      );

      // A cancellation must not poison the service's next online request.
      final result = await service.fetchFor(track);
      expect(result, isNull);
      expect(adapter.requestCount, 2);
      expect(adapter.requestTokens.last, isNot(same(firstToken)));
      expect(adapter.requestTokens.last!.isCancelled, isFalse);
    },
  );
}

class _MemoryLyricsKeyStorage implements LyricsKeyStorage {
  String? value;

  @override
  Future<String?> read(String key) async => value;

  @override
  Future<void> write(String key, String value) async {
    this.value = value;
  }

  @override
  Future<void> delete(String key) async {
    value = null;
  }
}

class _CancellationAwareAdapter implements HttpClientAdapter {
  final Completer<void> firstRequestStarted = Completer<void>();
  final List<CancelToken?> requestTokens = [];
  int requestCount = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requestCount++;
    requestTokens.add(options.cancelToken);

    if (requestCount == 1) {
      firstRequestStarted.complete();
      if (cancelFuture == null) {
        return Completer<ResponseBody>().future;
      }
      await cancelFuture;
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.cancel,
        message: 'Cancelled by test',
      );
    }

    final response = {
      'message': {
        'header': {'status_code': 200},
        'body': {'track_list': <Object>[]},
      },
    };
    return ResponseBody.fromBytes(
      utf8.encode(jsonEncode(response)),
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json; charset=utf-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}
