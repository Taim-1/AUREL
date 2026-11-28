import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'package:aurel/data/catalog/providers/jamendo_service.dart';
import 'package:aurel/data/repositories/library_repository.dart';

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  test('sends all discovery genres through one fuzzy OR request', () async {
    Map<String, dynamic>? capturedParameters;
    final dio = Dio(
      BaseOptions(
        baseUrl: 'https://api.jamendo.com/v3.0/',
        responseType: ResponseType.json,
        headers: const {'Accept': 'application/json'},
      ),
    );
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          capturedParameters =
              Map<String, dynamic>.from(options.queryParameters);
          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'headers': {'status': 'success'},
                'results': <dynamic>[],
              },
            ),
          );
        },
      ),
    );

    final service = JamendoService(
      LibraryRepository(SharedPreferencesAsync()),
      dio: dio,
    );
    await service.setClientId('aurel-test-client');

    await service.byFuzzyTags(
      const [
        'lounge',
        'classical',
        'electronic',
        'jazz',
        'pop',
        'hiphop',
        'relaxation',
        'rock',
        'songwriter',
        'world',
        'metal',
        'soundtrack',
      ],
      limit: 50,
      offset: 100,
    );

    expect(
      capturedParameters?['fuzzytags'],
      'lounge classical electronic jazz pop hiphop relaxation rock songwriter world metal soundtrack',
    );
    expect(capturedParameters?['boost'], 'popularity_month');
    expect(capturedParameters?['limit'], '50');
    expect(capturedParameters?['offset'], '100');
    expect(capturedParameters?['client_id'], 'aurel-test-client');
  });

  test('returns no results without issuing a request when tags are empty',
      () async {
    var requestCount = 0;
    final dio = Dio(
      BaseOptions(
        baseUrl: 'https://api.jamendo.com/v3.0/',
        responseType: ResponseType.json,
      ),
    );
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          requestCount++;
          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'headers': {'status': 'success'},
                'results': <dynamic>[],
              },
            ),
          );
        },
      ),
    );

    final service = JamendoService(
      LibraryRepository(SharedPreferencesAsync()),
      dio: dio,
    );
    await service.setClientId('aurel-test-client');

    expect(await service.byFuzzyTags(const []), isEmpty);
    expect(requestCount, 0);
  });
}
