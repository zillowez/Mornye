import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mornye/l10n/l10n.dart';
import 'package:mornye/models/track.dart';
import 'package:mornye/providers/download_queue_provider.dart';
import 'package:mornye/providers/library_collections_provider.dart';
import 'package:mornye/providers/local_library_provider.dart';
import 'package:mornye/providers/settings_provider.dart';
import 'package:mornye/screens/library_tracks_folder_screen.dart';
import 'package:mornye/services/link/desktop/link_desktop_host.dart';
import 'package:mornye/theme/app_theme.dart';
import 'package:mornye/theme/mornye_theme.dart';
import 'package:mornye/widgets/album_detail_header.dart';
import 'package:mornye/widgets/mornye_artist_header.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fixed_settings.dart';

final _entries = [
  for (final id in ['a', 'b'])
    CollectionTrackEntry(
      key: id,
      addedAt: DateTime(2026),
      track: Track(
        id: id,
        name: 'Song $id',
        artistName: 'Artist',
        albumName: 'Album',
        duration: 180,
      ),
    ),
];

class _Collections extends LibraryCollectionsNotifier {
  _Collections(this.cover);

  final String? cover;

  @override
  LibraryCollectionsState build() => LibraryCollectionsState(
    isLoaded: true,
    loved: _entries,
    wishlist: _entries,
    playlists: [
      UserPlaylistCollection(
        id: 'mix',
        name: 'My mix',
        coverImagePath: cover,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
        tracks: _entries,
      ),
    ],
  );

  @override
  Future<void> ensurePlaylistLoaded(String id) async {}
}

class _Library extends LocalLibraryNotifier {
  @override
  LocalLibraryState build() => LocalLibraryState();
}

class _History extends DownloadHistoryNotifier {
  @override
  DownloadHistoryState build() => DownloadHistoryState();
}

class _Host extends LinkDesktopHost {
  @override
  LinkDesktopHostState build() => const LinkDesktopHostState();
}

void main() {
  final png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aRZkAAAAASUVORK5CYII=',
  );
  late Directory directory;
  late File cover;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    directory = await Directory.systemTemp.createTemp('playlist_cover_');
    cover = File('${directory.path}/cover.png');
  });
  tearDown(() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  Future<void> open(
    WidgetTester tester, {
    required bool mornye,
    LibraryTracksFolderMode mode = LibraryTracksFolderMode.playlist,
    bool customCover = true,
  }) async {
    tester.view.physicalSize = const Size(430, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await cover.writeAsBytes(png);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsProvider.overrideWith(FixedSettingsNotifier.new),
            libraryCollectionsProvider.overrideWith(
              () => _Collections(customCover ? cover.path : null),
            ),
            linkDesktopHostProvider.overrideWith(_Host.new),
            localLibraryProvider.overrideWith(_Library.new),
            downloadHistoryProvider.overrideWith(_History.new),
            downloadHistoryVisibleBatchExistsProvider.overrideWith(
              (ref, request) => const {},
            ),
            localLibraryCoverProvider.overrideWith(
              (ref, request) async => null,
            ),
            localLibraryFirstCoverProvider.overrideWith(
              (ref, request) async => null,
            ),
          ],
          child: MaterialApp(
            theme: mornye
                ? MornyeTheme.build(Brightness.dark)
                : AppTheme.light(),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: LibraryTracksFolderScreen(
              mode: mode,
              playlistId: mode == LibraryTracksFolderMode.playlist
                  ? 'mix'
                  : null,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    });
    await tester.pumpAndSettle();
  }

  testWidgets('a Mornye playlist takes its page color from its own cover', (
    tester,
  ) async {
    await open(tester, mornye: true);
    final surface = tester.widget<MornyeArtistSurface>(
      find.byType(MornyeArtistSurface),
    );
    expect(surface.imageSource, cover.path);
    expect(surface.neutralActions, isTrue);
    expect(
      tester
          .widget<AlbumDetailHeader>(find.byType(AlbumDetailHeader))
          .paletteSource,
      cover.path,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a Mornye playlist without a cover still gets the surface', (
    tester,
  ) async {
    await open(tester, mornye: true, customCover: false);
    expect(find.byType(MornyeArtistSurface), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a Material playlist header reads colors from its own cover', (
    tester,
  ) async {
    await open(tester, mornye: false);
    expect(find.byType(MornyeArtistSurface), findsNothing);
    expect(
      tester
          .widget<AlbumDetailHeader>(find.byType(AlbumDetailHeader))
          .paletteSource,
      cover.path,
    );
    expect(tester.takeException(), isNull);
  });

  for (final mode in [
    LibraryTracksFolderMode.loved,
    LibraryTracksFolderMode.wishlist,
  ]) {
    testWidgets('Mornye ${mode.name} songs keep the plain page', (
      tester,
    ) async {
      await open(tester, mornye: true, mode: mode);
      expect(find.byType(MornyeArtistSurface), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
}
