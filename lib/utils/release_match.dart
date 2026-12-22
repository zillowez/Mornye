import 'package:mornye/utils/album_artwork_match.dart';

const _unknownAlbums = {'', 'unknown', 'unknown album'};

/// Whether an album name tells which release a song is from.
bool isKnownRelease(String? album) =>
    !_unknownAlbums.contains((album ?? '').trim().toLowerCase());

/// Whether two songs with one title and artist can be the same song, judged
/// by their albums: false only when both albums are known and stay different
/// without their editions. Skits, intros and live takes often share a title
/// across albums, while "Album" and "Album (Deluxe Edition)" hold the same
/// recordings.
bool mayBeSameRelease(String? first, String? second) {
  if (!isKnownRelease(first) || !isKnownRelease(second)) return true;
  final mine = first!.trim().toLowerCase();
  final theirs = second!.trim().toLowerCase();
  if (mine == theirs) return true;
  final myTitle = artworkBaseTitle(mine);
  // A title of symbols only, such as "÷", has no text left to compare.
  return myTitle.isNotEmpty && myTitle == artworkBaseTitle(theirs);
}
