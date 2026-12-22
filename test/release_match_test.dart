import 'package:flutter_test/flutter_test.dart';
import 'package:mornye/models/download_history.dart';
import 'package:mornye/providers/download_history_provider.dart';
import 'package:mornye/services/history_database.dart';
import 'package:mornye/utils/release_match.dart';

DownloadHistoryItem _download(String album) => DownloadHistoryItem(
  id: album,
  trackName: 'Skit',
  artistName: 'Artist',
  albumName: album,
  filePath: '/music/$album/Skit.flac',
  service: 'test',
  downloadedAt: DateTime.utc(2026),
);

void main() {
  test('only two known and different albums rule a song out', () {
    expect(mayBeSameRelease('First Album', 'Second Album'), isFalse);
    expect(mayBeSameRelease('First Album', ' first album '), isTrue);
    expect(
      mayBeSameRelease('First Album', 'First Album (Deluxe Edition)'),
      isTrue,
    );
    expect(mayBeSameRelease('First Album', null), isTrue);
    expect(mayBeSameRelease('', 'Second Album'), isTrue);
    expect(mayBeSameRelease('Unknown Album', 'Second Album'), isTrue);
    expect(mayBeSameRelease('÷', '×'), isFalse);
    expect(mayBeSameRelease('÷', '÷'), isTrue);
  });

  test('loaded downloads do not answer for the title on another album', () {
    final state = DownloadHistoryState(items: [_download('First Album')]);
    HistoryLookupRequest lookup(String id, String album) =>
        HistoryLookupRequest(
          spotifyId: id,
          trackName: 'Skit',
          artistName: 'Artist',
          fallbackAlbum: album,
        );
    final first = lookup('1', 'First Album');
    final second = lookup('2', 'Second Album');

    expect(
      mergeVisibleHistoryLookupKeys(
        state: state,
        request: HistoryBatchLookupRequest([first, second]),
        persistedKeys: const {},
      ),
      {first.lookupKey},
    );
    expect(
      state.findByTrackAndArtist('Skit', 'Artist', albumName: 'Second Album'),
      isNull,
    );
    expect(state.findByTrackAndArtist('Skit', 'Artist'), isNotNull);
  });
}
