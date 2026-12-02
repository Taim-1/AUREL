import 'package:aurel/data/catalog/catalog_identity.dart';
import 'package:aurel/data/models/track.dart';
import 'package:flutter_test/flutter_test.dart';

Track recording({
  String id = 'one',
  String title = 'Blue Hour',
  String artist = 'Aurel Artist',
  String isrc = '',
  List<String> isrcs = const [],
  String mbid = '',
  String provider = 'test_provider',
  int duration = 200000,
}) => Track(
  id: id,
  title: title,
  artist: artist,
  recordingId: isrc,
  recordingIsrcs: isrcs,
  recordingMbid: mbid,
  providerId: provider,
  durationMs: duration,
  streamUrl: 'https://example.com/audio.mp3',
);

void main() {
  group('CatalogIdentity ISRC aggregation', () {
    test('merges valid ISRCs across providers in stable order', () {
      final first = recording(
        id: 'audius-1',
        provider: 'audius',
        isrc: 'us-abc-26-00001',
        isrcs: ['USABC2600002', 'MALFORMED'],
      );
      final second = recording(
        id: 'jamendo-1',
        provider: 'jamendo',
        isrc: 'USABC2600002',
        isrcs: ['USABC2600003', 'USABC2600001'],
      );

      expect(
        CatalogIdentity.mergeIsrcs([
          first,
          second,
        ], primaryIsrc: 'GB-XYZ-25-00009'),
        ['GBXYZ2500009', 'USABC2600001', 'USABC2600002', 'USABC2600003'],
      );
    });

    test('returns an immutable empty list when no valid ISRC exists', () {
      final result = CatalogIdentity.mergeIsrcs([
        recording(isrc: 'invalid'),
        recording(id: 'other', isrcs: ['NOT-AN-ISRC']),
      ]);

      expect(result, isEmpty);
      expect(() => result.add('USABC2600001'), throwsUnsupportedError);
    });

    test(
      'deduplicates identifiers after punctuation and case normalization',
      () {
        final result = CatalogIdentity.mergeIsrcs([
          recording(isrc: 'US-ABC-26-00001'),
          recording(id: 'another', isrc: 'usabc2600001'),
        ]);

        expect(result, ['USABC2600001']);
      },
    );
  });

  group('CatalogIdentity keys', () {
    test('canonical key is shared across providers for a verified MBID', () {
      final first = recording(
        id: 'audius-1',
        provider: 'audius',
        mbid: '13dd61c7-ce73-4e97-9f0c-9f0e53144411',
      );
      final second = recording(
        id: 'jamendo-8',
        provider: 'jamendo',
        mbid: '13DD61C7-CE73-4E97-9F0C-9F0E53144411',
      );

      expect(CatalogIdentity.keyOf(first), CatalogIdentity.keyOf(second));
      expect(
        CatalogIdentity.providerKeyOf(first),
        isNot(CatalogIdentity.providerKeyOf(second)),
      );
    });

    test(
      'provider key distinguishes empty-ID records from different providers',
      () {
        final first = recording(id: '', provider: 'audius');
        final second = recording(id: '', provider: 'jamendo');

        expect(
          CatalogIdentity.providerKeyOf(first),
          isNot(CatalogIdentity.providerKeyOf(second)),
        );
      },
    );

    test('provider key remains stable for one no-ID catalogue result', () {
      final first = recording(id: '', provider: 'jamendo');
      final second = recording(
        id: '',
        provider: 'jamendo',
        title: '  blue   hour ',
      );

      expect(
        CatalogIdentity.providerKeyOf(first),
        CatalogIdentity.providerKeyOf(second),
      );
    });
  });

  group('CatalogIdentity', () {
    test('ignores malformed MBIDs as cross-provider identity evidence', () {
      final malformedA = recording(
        id: 'source-a',
        provider: 'audius',
        mbid: 'not-a-valid-mbid',
        title: 'Different title',
        artist: 'Different artist',
        duration: 210000,
      );
      final malformedB = recording(
        id: 'source-b',
        provider: 'jamendo',
        mbid: 'not-a-valid-mbid',
        title: 'Another title',
        artist: 'Another artist',
        duration: 240000,
      );

      expect(CatalogIdentity.keyOf(malformedA), isNot(startsWith('mbid:')));
      expect(CatalogIdentity.matches(malformedA, malformedB), isFalse);
      expect(
        CatalogIdentity.providerKeyOf(malformedA),
        isNot(CatalogIdentity.providerKeyOf(malformedB)),
      );
    });

    test(
      'keeps explicit alternate versions separate even with a shared ISRC',
      () {
        final original = recording(title: 'Blue Hour', isrc: 'USABC2600001');
        final remix = recording(
          id: 'remix',
          title: 'Blue Hour (Official Remix)',
          isrc: 'USABC2600001',
          provider: 'audius',
        );

        expect(CatalogIdentity.matches(original, remix), isFalse);
        expect(
          CatalogIdentity.keyOf(original),
          isNot(CatalogIdentity.keyOf(remix)),
        );
        expect(CatalogIdentity.group([original, remix]), hasLength(2));
      },
    );

    test(
      'keeps live and acoustic versions separate even with a shared MBID',
      () {
        const mbid = '13dd61c7-ce73-4e97-9f0c-9f0e53144411';
        final studio = recording(mbid: mbid);
        final live = recording(
          id: 'live',
          title: 'Blue Hour (Live at Wembley)',
          mbid: mbid,
          provider: 'audius',
        );
        final acoustic = recording(
          id: 'acoustic',
          title: 'Blue Hour - Acoustic',
          mbid: mbid,
          provider: 'wikimedia_commons',
        );

        expect(CatalogIdentity.matches(studio, live), isFalse);
        expect(CatalogIdentity.matches(studio, acoustic), isFalse);
        expect(CatalogIdentity.matches(live, acoustic), isFalse);
        expect(CatalogIdentity.group([studio, live, acoustic]), hasLength(3));
      },
    );

    test(
      'does not treat an ordinary title containing live as a live version',
      () {
        final first = recording(title: 'Live Your Life');
        final second = recording(
          id: 'same-song',
          title: 'Live Your Life',
          provider: 'audius',
        );

        expect(CatalogIdentity.matches(first, second), isTrue);
      },
    );

    test('detects alternate markers anywhere inside a bracketed title', () {
      final original = recording(title: 'Blue Hour', isrc: 'USABC2600001');
      final remix = recording(
        id: 'official-remix',
        title: 'Blue Hour (Official Remix)',
        isrc: 'USABC2600001',
        provider: 'audius',
      );

      expect(CatalogIdentity.matches(original, remix), isFalse);
      expect(CatalogIdentity.group([original, remix]), hasLength(2));
    });

    test('matches exact ISRC even when catalogue metadata differs', () {
      expect(
        CatalogIdentity.matches(
          recording(title: 'Blue Hour', isrc: 'US-ABC-26-00001'),
          recording(
            id: 'metadata',
            title: 'Blue Hour (Remastered)',
            isrc: 'USABC2600001',
          ),
        ),
        isTrue,
      );
    });

    test('matches any shared ISRC from a multi-ISRC recording', () {
      expect(
        CatalogIdentity.matches(
          recording(
            title: 'Blue Hour',
            isrcs: ['USABC2600001', 'USABC2600002'],
          ),
          recording(
            id: 'other-provider',
            title: 'Alternate title metadata',
            artist: 'Different formatting',
            isrc: 'US-ABC-26-00002',
          ),
        ),
        isTrue,
      );
    });

    test('does not merge disjoint multi-ISRC sets', () {
      expect(
        CatalogIdentity.matches(
          recording(isrcs: ['USABC2600001', 'USABC2600002']),
          recording(
            id: 'different-recording',
            isrcs: ['USABC2600003', 'USABC2600004'],
          ),
        ),
        isFalse,
      );
    });

    test('groups a provider result matching a secondary ISRC exactly once', () {
      final metadata = recording(
        id: 'musicbrainz-recording',
        provider: 'musicbrainz',
        mbid: '13dd61c7-ce73-4e97-9f0c-9f0e53144411',
        isrcs: ['USABC2600001', 'USABC2600002'],
      );
      final provider = recording(
        id: 'audius-track',
        provider: 'audius',
        isrc: 'USABC2600002',
      );

      final groups = CatalogIdentity.group([metadata, provider]);

      expect(groups, hasLength(1));
      expect(groups.single, [metadata, provider]);
    });

    test('matches fallback title, artist and close duration', () {
      expect(
        CatalogIdentity.matches(
          recording(title: 'Blue Hour!', duration: 200000),
          recording(
            id: 'other-source',
            title: 'blue   hour',
            artist: 'AUREL ARTIST',
            duration: 204500,
          ),
        ),
        isTrue,
      );
    });

    test(
      'does not bridge an MBID-only record to a different ISRC-only record',
      () {
        final mbidOnly = recording(
          id: 'musicbrainz-recording',
          provider: 'musicbrainz',
          mbid: '13dd61c7-ce73-4e97-9f0c-9f0e53144411',
          duration: 200000,
        );
        final isrcOnly = recording(
          id: 'licensed-provider-copy',
          provider: 'wikimedia_commons',
          isrc: 'USABC2600001',
          duration: 200000,
        );

        expect(CatalogIdentity.matches(mbidOnly, isrcOnly), isFalse);
        expect(CatalogIdentity.group([mbidOnly, isrcOnly]), hasLength(2));
      },
    );

    test(
      'still permits a metadata fallback when only one side has a verified ID',
      () {
        final identifiedMetadata = recording(
          id: 'musicbrainz-recording',
          provider: 'musicbrainz',
          mbid: '13dd61c7-ce73-4e97-9f0c-9f0e53144411',
          duration: 200000,
        );
        final unlabelledAudio = recording(
          id: 'commons-audio',
          provider: 'wikimedia_commons',
          duration: 204000,
        );

        expect(
          CatalogIdentity.matches(identifiedMetadata, unlabelledAudio),
          isTrue,
        );
      },
    );

    test('ignores malformed ISRCs instead of treating them as identity', () {
      expect(
        CatalogIdentity.matches(
          recording(isrc: 'NOT-A-REAL-ISRC'),
          recording(
            id: 'other',
            isrc: 'NOTAREALISRC',
            title: 'Different Track',
            artist: 'Different Artist',
          ),
        ),
        isFalse,
      );
    });

    test('does not merge different ISRCs', () {
      expect(
        CatalogIdentity.matches(
          recording(isrc: 'USABC2600001'),
          recording(id: 'other', isrc: 'USABC2600002'),
        ),
        isFalse,
      );
    });

    test('keeps meaningful versions separate without matching ISRCs', () {
      expect(
        CatalogIdentity.matches(
          recording(title: 'Blue Hour'),
          recording(id: 'live', title: 'Blue Hour (Live)'),
        ),
        isFalse,
      );
      expect(
        CatalogIdentity.matches(
          recording(title: 'Blue Hour'),
          recording(id: 'remix', title: 'Blue Hour Remix'),
        ),
        isFalse,
      );
    });

    test('does not let an ambiguous entry bridge different ISRCs', () {
      final first = recording(
        id: 'first',
        title: 'Same Title',
        isrc: 'USABC2600001',
        duration: 200000,
      );
      final second = recording(
        id: 'second',
        title: 'Same Title',
        isrc: 'USABC2600002',
        duration: 204000,
      );
      final ambiguous = recording(
        id: 'ambiguous',
        title: 'Same Title',
        duration: 202000,
      );

      final groups = CatalogIdentity.group([first, second, ambiguous]);

      expect(groups, hasLength(3));
      expect(groups[0], [first]);
      expect(groups[1], [second]);
      expect(groups[2], [ambiguous]);
    });

    test('does not let an ambiguous first result bridge conflicting IDs', () {
      final first = recording(
        id: 'first',
        isrc: 'USABC2600001',
        duration: 200000,
      );
      final second = recording(
        id: 'second',
        isrc: 'USABC2600002',
        duration: 204000,
      );
      final ambiguous = recording(id: 'ambiguous', duration: 202000);

      final groups = CatalogIdentity.group([ambiguous, first, second]);

      expect(groups, hasLength(2));
      expect(
        groups.any((group) => group.contains(first) && group.contains(second)),
        isFalse,
      );
    });

    test('does not merge conflicting ISRCs even when the MBID agrees', () {
      expect(
        CatalogIdentity.matches(
          recording(
            mbid: '13dd61c7-ce73-4e97-9f0c-9f0e53144411',
            isrc: 'USABC2600001',
          ),
          recording(
            id: 'other',
            mbid: '13dd61c7-ce73-4e97-9f0c-9f0e53144411',
            isrc: 'USABC2600002',
          ),
        ),
        isFalse,
      );
    });

    test('does not merge when duration is missing', () {
      expect(
        CatalogIdentity.matches(
          recording(duration: 0),
          recording(id: 'other', duration: 0),
        ),
        isFalse,
      );
    });

    test('does not merge tracks outside the duration tolerance', () {
      expect(
        CatalogIdentity.matches(
          recording(duration: 200000),
          recording(id: 'other', duration: 205001),
        ),
        isFalse,
      );
    });

    test(
      'same provider track ID remains authoritative despite metadata conflicts',
      () {
        final first = recording(
          id: 'jamendo-42',
          provider: 'jamendo',
          isrc: 'USABC2600001',
        );
        final duplicate = recording(
          id: 'jamendo-42',
          provider: 'jamendo',
          isrc: 'USABC2600002',
        );

        expect(CatalogIdentity.matches(first, duplicate), isTrue);
        expect(CatalogIdentity.group([first, duplicate]), hasLength(1));
      },
    );

    test('matches the same provider track ID without metadata', () {
      final first = recording(
        id: 'jamendo-42',
        duration: 0,
        provider: 'jamendo',
      );
      final duplicate = recording(
        id: 'jamendo-42',
        title: 'Different catalogue formatting',
        artist: 'A different text credit',
        duration: 0,
        provider: 'jamendo',
      );

      expect(CatalogIdentity.matches(first, duplicate), isTrue);
      expect(CatalogIdentity.group([first, duplicate]), hasLength(1));
    });

    test('matches exact MusicBrainz recording MBID across catalogues', () {
      expect(
        CatalogIdentity.matches(
          recording(mbid: '13dd61c7-ce73-4e97-9f0c-9f0e53144411'),
          recording(
            id: 'lastfm',
            title: 'Different title formatting',
            artist: 'Different artist formatting',
            mbid: '13DD61C7-CE73-4E97-9F0C-9F0E53144411',
          ),
        ),
        isTrue,
      );
    });

    test(
      'uses exact ISRC when duplicate catalogue entries have different MBIDs',
      () {
        expect(
          CatalogIdentity.matches(
            recording(
              mbid: '13dd61c7-ce73-4e97-9f0c-9f0e53144411',
              isrc: 'USABC2600001',
            ),
            recording(
              id: 'duplicate-recording-entity',
              mbid: 'ba8701ba-dc7c-4bca-9c83-846ee8c3d576',
              isrc: 'USABC2600001',
            ),
          ),
          isTrue,
        );
      },
    );

    test('does not merge conflicting verified recording MBIDs', () {
      expect(
        CatalogIdentity.matches(
          recording(mbid: '13dd61c7-ce73-4e97-9f0c-9f0e53144411'),
          recording(
            id: 'different-recording',
            mbid: 'ba8701ba-dc7c-4bca-9c83-846ee8c3d576',
          ),
        ),
        isFalse,
      );
    });
  });
}
