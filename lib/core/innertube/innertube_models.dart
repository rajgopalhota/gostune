class SongItem {
  final String id;
  final String title;
  final String artist;
  final String? album;
  final String thumbnail;
  final int durationSec;
  final String? playlistId;

  const SongItem({
    required this.id,
    required this.title,
    required this.artist,
    this.album,
    required this.thumbnail,
    this.durationSec = 0,
    this.playlistId,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artist': artist,
        'album': album,
        'thumbnail': thumbnail,
        'durationSec': durationSec,
        'playlistId': playlistId,
      };

  factory SongItem.fromJson(Map<String, dynamic> json) => SongItem(
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? 'Unknown Track',
        artist: json['artist'] as String? ?? 'Unknown Artist',
        album: json['album'] as String?,
        thumbnail: json['thumbnail'] as String? ?? '',
        durationSec: (json['durationSec'] as num?)?.toInt() ?? 0,
        playlistId: json['playlistId'] as String?,
      );
}

class ShelfSection {
  final String title;
  final List<SongItem> items;

  const ShelfSection({required this.title, required this.items});
}

class MoodItem {
  final String title;
  final String browseId;
  final String? params;
  final int stripeColor;

  const MoodItem({
    required this.title,
    required this.browseId,
    this.params,
    required this.stripeColor,
  });
}

class NextResult {
  final List<SongItem> items;
  final String? continuation;
  final String? automixPlaylistId;
  final String? lyricsBrowseId;

  const NextResult({
    required this.items,
    this.continuation,
    this.automixPlaylistId,
    this.lyricsBrowseId,
  });
}

class StreamResolution {
  final String url;
  final String mimeType;
  final int bitrate;
  final String userAgent;

  const StreamResolution({
    required this.url,
    required this.mimeType,
    required this.bitrate,
    required this.userAgent,
  });
}

class LyricLine {
  final Duration timestamp;
  final String text;

  const LyricLine({required this.timestamp, required this.text});
}

class LyricsResult {
  final List<LyricLine> synced;
  final String? plainText;

  const LyricsResult({this.synced = const [], this.plainText});
}
