import 'dart:convert';
import 'package:dio/dio.dart';
import 'innertube_client.dart';
import 'innertube_models.dart';

class InnerTubeService {
  InnerTubeService()
      : _dio = Dio(BaseOptions(
          baseUrl: 'https://music.youtube.com/youtubei/v1/',
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 12),
        ));

  final Dio _dio;
  String? _visitorData;
  Future<void>? _visitorFuture;
  final Map<String, String> _lyricsBrowseIds = {};

  Future<void> _ensureVisitorData() {
    if (_visitorData != null) return Future.value();
    return _visitorFuture ??= _fetchVisitorData();
  }

  Future<void> _fetchVisitorData() async {
    try {
      final res = await _dio.get<String>(
        'https://music.youtube.com/sw.js_data',
        options: Options(
          headers: {'User-Agent': YouTubeClientProfile.webRemix.userAgent},
          responseType: ResponseType.plain,
        ),
      );
      final body = res.data ?? '';
      if (body.length > 5) {
        final decoded = jsonDecode(body.substring(5));
        if (decoded is List && decoded.isNotEmpty) {
          final inner = decoded[0];
          if (inner is List && inner.length > 2 && inner[2] is List) {
            for (final item in inner[2] as List) {
              if (item is String && item.startsWith('Cgt')) {
                _visitorData = item;
                break;
              }
            }
          }
        }
      }
    } catch (_) {
      // Allow requests without visitorData if sw.js_data fails
    }
  }

  Future<Map<String, dynamic>> _post(
    String endpoint,
    YouTubeClientProfile client,
    Map<String, dynamic> body, {
    String? continuation,
    bool includeVisitorData = true,
  }) async {
    if (includeVisitorData) {
      await _ensureVisitorData();
    }
    final gl = YouTubeClientProfile.defaultCountryCode();
    final hl = YouTubeClientProfile.defaultLanguageCode();

    final payload = {
      'context': client.toContext(
        gl: gl,
        hl: hl,
        visitorData: includeVisitorData ? _visitorData : null,
        thirdPartyEmbedUrl: client == YouTubeClientProfile.tvHtml5 && body['videoId'] != null
            ? 'https://www.youtube.com/watch?v=${body['videoId']}'
            : null,
      ),
      ...body,
    };

    final response = await _dio.post<Map<String, dynamic>>(
      endpoint,
      queryParameters: {
        'key': client.apiKey,
        'prettyPrint': false,
        if (continuation != null) 'continuation': continuation,
        if (continuation != null) 'ctoken': continuation,
      },
      data: payload,
      options: Options(
        headers: {
          'Content-Type': 'application/json',
          'X-Goog-Api-Format-Version': '1',
          'X-YouTube-Client-Name': client.clientId,
          'X-YouTube-Client-Version': client.clientVersion,
          'User-Agent': client.userAgent,
          if (client.referer != null) ...{
            'x-origin': 'https://music.youtube.com',
            'Referer': client.referer!,
          },
        },
      ),
    );
    return response.data ?? <String, dynamic>{};
  }

  Future<List<ShelfSection>> getHomeFeed() async {
    final data = await _post('browse', YouTubeClientProfile.webRemix, {
      'browseId': 'FEmusic_home',
    });
    return _parseBrowseShelves(data);
  }

  Future<List<MoodItem>> getMoodsAndGenres() async {
    final data = await _post('browse', YouTubeClientProfile.webRemix, {
      'browseId': 'FEmusic_moods_and_genres',
    });
    final items = <MoodItem>[];
    final sections = _extractSectionListContents(data);
    for (final sec in sections) {
      if (sec is! Map) continue;
      final grid = sec['gridRenderer'] as Map<String, dynamic>?;
      final gridItems = grid?['items'] as List?;
      if (gridItems == null) continue;
      for (final raw in gridItems) {
        if (raw is! Map<String, dynamic>) continue;
        final btn = raw['musicNavigationButtonRenderer'] as Map<String, dynamic>?;
        if (btn == null) continue;
        final title = _runsText(btn['buttonText']);
        final browseEndpoint =
            (btn['clickCommand'] as Map<String, dynamic>?)?['browseEndpoint'] as Map<String, dynamic>?;
        final browseId = browseEndpoint?['browseId'] as String?;
        if (title.isEmpty || browseId == null) continue;
        final color = (btn['solid'] as Map<String, dynamic>?)?['leftStripeColor'] as int? ?? 0xFF6890D8;
        items.add(MoodItem(
          title: title,
          browseId: browseId,
          params: browseEndpoint?['params'] as String?,
          stripeColor: color,
        ));
      }
    }
    return items;
  }

  Future<List<ShelfSection>> browseMoodOrCategory(String browseId, {String? params}) async {
    final data = await _post('browse', YouTubeClientProfile.webRemix, {
      'browseId': browseId,
      if (params != null) 'params': params,
    });
    return _parseBrowseShelves(data);
  }

  String _normalizeBrowseId(String id) {
    if (id.startsWith('VL') ||
        id.startsWith('MPREb_') ||
        id.startsWith('UC') ||
        id.startsWith('FE')) {
      return id;
    }
    return 'VL$id';
  }

  Future<List<SongItem>> getPlaylistSongs(
    String playlistId, {
    String fallbackThumbnail = '',
  }) async {
    final id = _normalizeBrowseId(playlistId);
    final data = await _post('browse', YouTubeClientProfile.webRemix, {'browseId': id});
    final songs = <SongItem>[];

    final contentsRoot = data['contents'] as Map?;
    final twoCol = contentsRoot?['twoColumnBrowseResultsRenderer'] as Map?;
    final singleCol = contentsRoot?['singleColumnBrowseResultsRenderer'] as Map?;
    final tabs = (twoCol?['tabs'] as List?) ?? (singleCol?['tabs'] as List?);
    final secondary = twoCol?['secondaryContents'];

    String headerThumb = fallbackThumbnail;
    final headerSec = _extractSectionListFromTabs(tabs);
    for (final sec in headerSec) {
      if (sec is! Map) continue;
      final hdr = sec['musicResponsiveHeaderRenderer'] ?? sec['musicDetailHeaderRenderer'];
      if (hdr is Map) {
        final t = _lastThumb(hdr['thumbnail']?['musicThumbnailRenderer']?['thumbnail']);
        if (t.isNotEmpty) {
          headerThumb = t;
          break;
        }
      }
    }

    final sections = <dynamic>[
      ...headerSec,
      if (secondary is Map) ...?((secondary['sectionListRenderer'] as Map?)?['contents'] as List?),
    ];

    for (final sec in sections) {
      if (sec is! Map) continue;
      final shelf = (sec['musicPlaylistShelfRenderer'] ?? sec['musicShelfRenderer']) as Map?;
      final contents = shelf?['contents'] as List?;
      if (contents == null) continue;
      for (final item in contents) {
        if (item is! Map) continue;
        final song = _parseResponsiveListItem(
          item['musicResponsiveListItemRenderer'],
          fallbackThumbnail: headerThumb,
        );
        if (song != null) songs.add(song);
      }
    }
    return songs;
  }

  Future<List<String>> getSearchSuggestions(String query) async {
    if (query.trim().isEmpty) return [];
    final data = await _post('music/get_search_suggestions', YouTubeClientProfile.webRemix, {
      'input': query.trim(),
    });
    final out = <String>[];
    final contents = data['contents'] as List?;
    if (contents == null || contents.isEmpty) return out;
    final section = (contents[0] as Map?)?['searchSuggestionsSectionRenderer']?['contents'] as List?;
    if (section == null) return out;
    for (final entry in section) {
      final text = _runsText((entry as Map?)?['searchSuggestionRenderer']?['suggestion']);
      if (text.isNotEmpty) out.add(text);
    }
    return out;
  }

  Future<List<SongItem>> searchSongs(String query) async {
    final data = await _post('search', YouTubeClientProfile.webRemix, {
      'query': query.trim(),
      'params': 'EgWKAQIIAWoKEAkQBRAKEAMQBA%3D%3D', // FILTER_SONG
    });
    final songs = <SongItem>[];
    final tabs = (data['contents'] as Map?)?['tabbedSearchResultsRenderer']?['tabs'] as List?;
    for (final sec in _extractSectionListFromTabs(tabs)) {
      final shelf = (sec as Map?)?['musicShelfRenderer'] as Map?;
      final contents = shelf?['contents'] as List?;
      if (contents == null) continue;
      for (final entry in contents) {
        final song = _parseResponsiveListItem((entry as Map?)?['musicResponsiveListItemRenderer']);
        if (song != null) songs.add(song);
      }
    }
    return songs;
  }

  Future<NextResult> getNext({
    String? videoId,
    String? playlistId,
    String? continuation,
  }) async {
    final data = await _post(
      'next',
      YouTubeClientProfile.webRemix,
      {
        if (videoId != null) 'videoId': videoId,
        if (playlistId != null) 'playlistId': playlistId,
        'isAudioOnly': true,
      },
      continuation: continuation,
    );

    final watchNext = (data['contents'] as Map?)?['singleColumnMusicWatchNextResultsRenderer']
        ?['tabbedRenderer']?['watchNextTabbedResultsRenderer']?['tabs'] as List?;
    final lyricsTab = (watchNext != null && watchNext.length > 1) ? watchNext[1] as Map? : null;
    final lyricsBrowseId =
        lyricsTab?['tabRenderer']?['endpoint']?['browseEndpoint']?['browseId'] as String?;

    if (videoId != null && lyricsBrowseId != null && lyricsBrowseId.isNotEmpty) {
      _lyricsBrowseIds[videoId] = lyricsBrowseId;
    }

    final queueRenderer = (watchNext?.firstOrNull as Map?)?['tabRenderer']?['content']?['musicQueueRenderer'];
    final panel = (data['continuationContents'] as Map?)?['playlistPanelContinuation'] ??
        queueRenderer?['content']?['playlistPanelRenderer'];

    final contents = (panel as Map?)?['contents'] as List? ?? const [];
    final items = <SongItem>[];
    String? automixPlaylistId;

    for (final raw in contents) {
      if (raw is! Map) continue;
      final vidRenderer = raw['playlistPanelVideoRenderer'] as Map<String, dynamic>?;
      if (vidRenderer != null) {
        final song = _parsePlaylistPanelVideo(vidRenderer);
        if (song != null) items.add(song);
      }
      final automix = raw['automixPreviewVideoRenderer']?['content']?['automixPlaylistVideoRenderer']
          ?['navigationEndpoint']?['watchPlaylistEndpoint']?['playlistId'] as String?;
      if (automix != null && automix.isNotEmpty) {
        automixPlaylistId = automix;
      }
    }

    String? nextContinuation;
    final continuations = panel?['continuations'] as List?;
    if (continuations != null && continuations.isNotEmpty) {
      nextContinuation = (continuations.first as Map?)?['nextRadioContinuationData']?['continuation'] as String? ??
          (continuations.first as Map?)?['nextContinuationData']?['continuation'] as String?;
    }

    if (automixPlaylistId != null && items.length <= 2) {
      final radioRes = await getNext(playlistId: automixPlaylistId);
      return NextResult(
        items: [...items, ...radioRes.items.where((r) => !items.any((i) => i.id == r.id))],
        continuation: radioRes.continuation,
        automixPlaylistId: automixPlaylistId,
        lyricsBrowseId: lyricsBrowseId,
      );
    }

    return NextResult(
      items: items,
      continuation: nextContinuation,
      automixPlaylistId: automixPlaylistId,
      lyricsBrowseId: lyricsBrowseId,
    );
  }

  Future<StreamResolution> resolveAudioStream(SongItem song) async {
    final videoId = song.id;
    final clients = [
      YouTubeClientProfile.ios,
      YouTubeClientProfile.android,
    ];

    // 1. Try direct InnerTube stream only if range >= 400KB is actually readable (not 403-capped)
    for (final client in clients) {
      try {
        final res = await _post(
          'player',
          client,
          {
            'videoId': videoId,
            'contentCheckOk': true,
            'racyCheckOk': true,
          },
          includeVisitorData: false,
        );
        final stream = _pickBestAudioFormat(res, client.userAgent);
        if (stream != null && await _probeStreamReadable(stream)) {
          return stream;
        }
      } catch (_) {
        // Try next client
      }
    }

    // 2. Fallback: JioSaavn 320kbps AAC/MP4 stream matching title + artist
    final saavnStream = await _resolveViaSaavn(song);
    if (saavnStream != null) return saavnStream;

    // 3. Fallback: public Piped API mirrors
    const pipedMirrors = [
      'https://api.piped.private.coffee',
      'https://pipedapi.kavin.rocks',
    ];
    for (final base in pipedMirrors) {
      try {
        final pipedRes = await _dio.get<Map<String, dynamic>>(
          '$base/streams/$videoId',
          options: Options(
            headers: {'Accept': 'application/json'},
            sendTimeout: const Duration(seconds: 4),
            receiveTimeout: const Duration(seconds: 5),
          ),
        );
        final audioStreams = (pipedRes.data?['audioStreams'] as List?) ?? const [];
        Map<String, dynamic>? best;
        var bestScore = -1;
        for (final raw in audioStreams) {
          if (raw is! Map<String, dynamic>) continue;
          final url = raw['url'] as String?;
          final mime = raw['mimeType'] as String? ?? '';
          final bitrate = (raw['bitrate'] as num?)?.toInt() ?? 0;
          final bonus = mime.contains('mp4') ? 20000 : 0;
          if (url != null && url.isNotEmpty && bitrate + bonus > bestScore) {
            bestScore = bitrate + bonus;
            best = raw;
          }
        }
        if (best != null) {
          return StreamResolution(
            url: best['url'] as String,
            mimeType: best['mimeType'] as String? ?? 'audio/mp4',
            bitrate: (best['bitrate'] as num?)?.toInt() ?? 0,
            userAgent: YouTubeClientProfile.webRemix.userAgent,
          );
        }
      } catch (_) {
        // Try next mirror
      }
    }

    throw Exception('No playable audio stream found for $videoId');
  }

  Future<bool> _probeStreamReadable(StreamResolution stream) async {
    try {
      final res = await _dio.get<List<int>>(
        stream.url,
        options: Options(
          headers: {
            'User-Agent': stream.userAgent,
            'Range': 'bytes=400000-400127',
          },
          responseType: ResponseType.bytes,
          sendTimeout: const Duration(seconds: 4),
          receiveTimeout: const Duration(seconds: 4),
          validateStatus: (s) => s != null && s >= 200 && s < 400,
        ),
      );
      return (res.data?.isNotEmpty ?? false);
    } catch (_) {
      return false;
    }
  }

  Future<StreamResolution?> _resolveViaSaavn(SongItem song) async {
    final cleanTitle = _cleanTrackTitle(song.title);
    final cleanArtist = song.artist.split(',').first.split('&').first.trim();
    final queries = <String>[
      if (cleanArtist.isNotEmpty && cleanArtist != 'Unknown Artist') '$cleanTitle $cleanArtist',
      cleanTitle,
    ];

    const blockedTags = ['karaoke', 'nightcore', 'slowed', 'sped up', 'instrumental', '8d', 'ringtone'];
    final reqLower = song.title.toLowerCase();

    for (final q in queries) {
      if (q.trim().isEmpty) continue;
      try {
        final res = await _dio.get<Map<String, dynamic>>(
          'https://saavn.sumit.co/api/search/songs',
          queryParameters: {'query': q.trim(), 'limit': 8},
          options: Options(
            headers: {'Accept': 'application/json'},
            sendTimeout: const Duration(seconds: 6),
            receiveTimeout: const Duration(seconds: 8),
          ),
        );
        final results = (res.data?['data']?['results'] as List?) ?? const [];
        Map<String, dynamic>? bestItem;
        var bestScore = -999;

        for (final raw in results) {
          if (raw is! Map<String, dynamic>) continue;
          final downloads = raw['downloadUrl'] as List?;
          if (downloads == null || downloads.isEmpty) continue;

          final name = _decodeHtmlEntities((raw['name'] as String? ?? '')).toLowerCase();
          final primaryArtists = ((raw['artists'] as Map?)?['primary'] as List?)
                  ?.map((a) => (a as Map?)?['name']?.toString().toLowerCase() ?? '')
                  .join(' ') ??
              '';
          final dur = (raw['duration'] as num?)?.toInt() ?? 0;

          var score = 0;
          if (name == cleanTitle.toLowerCase()) {
            score += 50;
          } else if (name.contains(cleanTitle.toLowerCase())) {
            score += 25;
          }
          if (cleanArtist.isNotEmpty && primaryArtists.contains(cleanArtist.toLowerCase())) {
            score += 40;
          }
          if (song.durationSec > 0 && dur > 0) {
            final diff = (song.durationSec - dur).abs();
            if (diff <= 6) {
              score += 25;
            } else if (diff <= 20) {
              score += 10;
            } else if (diff > 60) {
              score -= 20;
            }
          }
          for (final tag in blockedTags) {
            if (name.contains(tag) && !reqLower.contains(tag)) {
              score -= 80;
            }
          }
          if (score > bestScore) {
            bestScore = score;
            bestItem = raw;
          }
        }

        if (bestItem != null && bestScore >= 10) {
          final downloads = bestItem['downloadUrl'] as List;
          final highest = downloads.last as Map<String, dynamic>;
          final streamUrl = highest['url'] as String?;
          if (streamUrl != null && streamUrl.isNotEmpty) {
            return StreamResolution(
              url: streamUrl,
              mimeType: 'audio/mp4',
              bitrate: 320000,
              userAgent: YouTubeClientProfile.webRemix.userAgent,
            );
          }
        }
      } catch (_) {
        // Try next query
      }
    }
    return null;
  }

  String _cleanTrackTitle(String title) {
    return title
        .replaceAll(RegExp(r'\s*[\(\[].*?(official|video|audio|lyrics|hd|4k|from\s+).*?[\)\]]', caseSensitive: false), '')
        .replaceAll(RegExp(r'\s*\|.*$'), '')
        .trim();
  }

  String _decodeHtmlEntities(String input) {
    return input
        .replaceAll('&quot;', '"')
        .replaceAll('&#039;', "'")
        .replaceAll('&amp;', '&');
  }

  Future<LyricsResult> getLyrics(SongItem song) async {
    // 1. Try LRCLIB for timestamped synced lyrics
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        'https://lrclib.net/api/get',
        queryParameters: {
          'track_name': song.title,
          'artist_name': song.artist,
          if (song.durationSec > 0) 'duration': song.durationSec,
        },
      );
      final syncedRaw = res.data?['syncedLyrics'] as String?;
      final plainRaw = res.data?['plainLyrics'] as String?;
      if (syncedRaw != null && syncedRaw.trim().isNotEmpty) {
        return LyricsResult(synced: _parseLrc(syncedRaw), plainText: plainRaw);
      }
      if (plainRaw != null && plainRaw.trim().isNotEmpty) {
        return LyricsResult(plainText: plainRaw);
      }
    } catch (_) {
      // Fallback to InnerTube static lyrics
    }

    try {
      var browseId = _lyricsBrowseIds[song.id];
      if (browseId == null) {
        final next = await getNext(videoId: song.id);
        browseId = next.lyricsBrowseId;
      }
      if (browseId != null && browseId.isNotEmpty) {
        final data = await _post('browse', YouTubeClientProfile.webRemix, {
          'browseId': browseId,
        });
        final contents = _extractSectionListContents(data);
        final text = _runsText((contents.firstOrNull as Map?)?['musicDescriptionShelfRenderer']?['description']);
        if (text.isNotEmpty) {
          return LyricsResult(plainText: text);
        }
      }
    } catch (_) {
      // Ignore lyrics failure
    }
    return const LyricsResult();
  }

  StreamResolution? _pickBestAudioFormat(Map<String, dynamic> playerJson, String userAgent) {
    final status = (playerJson['playabilityStatus'] as Map?)?['status'] as String?;
    if (status != 'OK') return null;
    final formats = (playerJson['streamingData'] as Map?)?['adaptiveFormats'] as List? ?? const [];
    Map<String, dynamic>? best;
    var bestScore = -1;
    for (final raw in formats) {
      if (raw is! Map<String, dynamic>) continue;
      final mime = raw['mimeType'] as String? ?? '';
      final url = raw['url'] as String?;
      if (!mime.startsWith('audio/') || url == null || url.isEmpty) continue;
      final bitrate = (raw['bitrate'] as num?)?.toInt() ?? 0;
      final bonus = mime.contains('mp4a') ? 20000 : 0; // Prefer AAC/m4a for widest Android/iOS compatibility
      final score = bitrate + bonus;
      if (score > bestScore) {
        bestScore = score;
        best = raw;
      }
    }
    if (best == null) return null;
    return StreamResolution(
      url: best['url'] as String,
      mimeType: best['mimeType'] as String? ?? 'audio/mp4',
      bitrate: (best['bitrate'] as num?)?.toInt() ?? 0,
      userAgent: userAgent,
    );
  }

  List<ShelfSection> _parseBrowseShelves(Map<String, dynamic> data) {
    final shelves = <ShelfSection>[];
    for (final sec in _extractSectionListContents(data)) {
      if (sec is! Map) continue;
      final carousel = sec['musicCarouselShelfRenderer'] as Map<String, dynamic>?;
      if (carousel != null) {
        final title = _runsText(
          carousel['header']?['musicCarouselShelfBasicHeaderRenderer']?['title'],
        );
        final items = <SongItem>[];
        for (final raw in (carousel['contents'] as List? ?? const [])) {
          if (raw is! Map) continue;
          final twoRow = raw['musicTwoRowItemRenderer'] as Map<String, dynamic>?;
          final listRow = raw['musicResponsiveListItemRenderer'] as Map<String, dynamic>?;
          final parsed = twoRow != null
              ? _parseTwoRowItem(twoRow)
              : listRow != null
                  ? _parseResponsiveListItem(listRow)
                  : null;
          if (parsed != null) items.add(parsed);
        }
        if (items.isNotEmpty) {
          shelves.add(ShelfSection(title: title.isEmpty ? 'Recommended' : title, items: items));
        }
      }
      final listShelf = sec['musicShelfRenderer'] as Map<String, dynamic>?;
      if (listShelf != null) {
        final title = _runsText(listShelf['title']);
        final items = <SongItem>[];
        for (final raw in (listShelf['contents'] as List? ?? const [])) {
          if (raw is! Map) continue;
          final parsed = _parseResponsiveListItem(raw['musicResponsiveListItemRenderer']);
          if (parsed != null) items.add(parsed);
        }
        if (items.isNotEmpty) {
          shelves.add(ShelfSection(title: title.isEmpty ? 'Tracks' : title, items: items));
        }
      }
    }
    return shelves;
  }

  List<dynamic> _extractSectionListContents(Map<String, dynamic> data) {
    final tabs = (data['contents'] as Map?)?['singleColumnBrowseResultsRenderer']?['tabs'] as List?;
    final fromTabs = _extractSectionListFromTabs(tabs);
    if (fromTabs.isNotEmpty) return fromTabs;
    return ((data['contents'] as Map?)?['sectionListRenderer']?['contents'] as List?) ?? const [];
  }

  List<dynamic> _extractSectionListFromTabs(List? tabs) {
    if (tabs == null || tabs.isEmpty) return const [];
    return ((tabs.first as Map?)?['tabRenderer']?['content']?['sectionListRenderer']?['contents'] as List?) ??
        const [];
  }

  SongItem? _parseTwoRowItem(Map<String, dynamic> item) {
    final nav = item['navigationEndpoint'] as Map<String, dynamic>?;
    final videoId = nav?['watchEndpoint']?['videoId'] as String?;
    final watchPlaylistId = nav?['watchEndpoint']?['playlistId'] as String?;
    final browseId = nav?['browseEndpoint']?['browseId'] as String?;
    final playlistId = watchPlaylistId ?? browseId;
    if (videoId == null && playlistId == null) return null;
    // Skip pure artist channel cards that have no playable watch endpoint
    if (videoId == null && playlistId != null && playlistId.startsWith('UC')) {
      return null;
    }
    final title = _runsText(item['title']);
    final artist = _runsText(item['subtitle']);
    final thumb = _lastThumb(item['thumbnailRenderer']?['musicThumbnailRenderer']?['thumbnail']);
    if (title.isEmpty) return null;
    return SongItem(
      id: videoId ?? '',
      title: title,
      artist: artist.isEmpty ? 'Playlist' : artist,
      thumbnail: thumb,
      playlistId: playlistId,
    );
  }

  SongItem? _parseResponsiveListItem(dynamic raw, {String fallbackThumbnail = ''}) {
    if (raw is! Map<String, dynamic>) return null;
    final playlistItemData = raw['playlistItemData'] as Map<String, dynamic>?;
    final overlayWatch = raw['overlay']?['musicItemThumbnailOverlayRenderer']?['content']
        ?['musicPlayButtonRenderer']?['playNavigationEndpoint']?['watchEndpoint'] as Map<String, dynamic>?;
    final videoId = (playlistItemData?['videoId'] as String?) ?? (overlayWatch?['videoId'] as String?);
    if (videoId == null || videoId.isEmpty) return null;

    final cols = raw['flexColumns'] as List? ?? const [];
    final title = cols.isNotEmpty
        ? _runsText(cols[0]?['musicResponsiveListItemFlexColumnRenderer']?['text'])
        : '';
    final subtitle = cols.length > 1
        ? _runsText(cols[1]?['musicResponsiveListItemFlexColumnRenderer']?['text'])
        : '';
    final parts = subtitle.split(' • ');
    final artist = parts.isNotEmpty && parts.first.trim().isNotEmpty ? parts.first.trim() : 'Unknown Artist';
    final durationSec = parts.length >= 2 ? _parseDuration(parts.last.trim()) : 0;
    final thumb = _lastThumb(raw['thumbnail']?['musicThumbnailRenderer']?['thumbnail']);
    if (title.isEmpty) return null;

    return SongItem(
      id: videoId,
      title: title,
      artist: artist,
      thumbnail: thumb.isNotEmpty ? thumb : fallbackThumbnail,
      durationSec: durationSec,
    );
  }

  SongItem? _parsePlaylistPanelVideo(Map<String, dynamic> r) {
    final videoId = r['videoId'] as String?;
    if (videoId == null || videoId.isEmpty) return null;
    final title = _runsText(r['title']);
    final byline = _runsText(r['longBylineText'] ?? r['shortBylineText']);
    final artist = byline.split(' • ').first.trim();
    final durationSec = _parseDuration(_runsText(r['lengthText']));
    final thumb = _lastThumb(r['thumbnail']);
    if (title.isEmpty) return null;
    return SongItem(
      id: videoId,
      title: title,
      artist: artist.isEmpty ? 'Unknown Artist' : artist,
      thumbnail: thumb,
      durationSec: durationSec,
    );
  }

  String _runsText(dynamic obj) {
    if (obj is! Map) return '';
    final runs = obj['runs'] as List?;
    if (runs == null) return '';
    return runs.map((r) => (r as Map?)?['text'] ?? '').join();
  }

  String _lastThumb(dynamic thumbnailObj) {
    final list = (thumbnailObj as Map?)?['thumbnails'] as List?;
    if (list == null || list.isEmpty) return '';
    return (list.last as Map?)?['url'] as String? ?? '';
  }

  int _parseDuration(String text) {
    final parts = text.split(':').map((e) => int.tryParse(e.trim())).toList();
    if (parts.any((e) => e == null)) return 0;
    if (parts.length == 2) return parts[0]! * 60 + parts[1]!;
    if (parts.length == 3) return parts[0]! * 3600 + parts[1]! * 60 + parts[2]!;
    return 0;
  }

  List<LyricLine> _parseLrc(String raw) {
    final reg = RegExp(r'\[(\d+):(\d+(?:\.\d+)?)\](.*)');
    final out = <LyricLine>[];
    for (final line in raw.split('\n')) {
      final m = reg.firstMatch(line);
      if (m == null) continue;
      final min = int.tryParse(m.group(1)!) ?? 0;
      final sec = double.tryParse(m.group(2)!) ?? 0;
      final text = m.group(3)?.trim() ?? '';
      if (text.isEmpty) continue;
      out.add(LyricLine(
        timestamp: Duration(milliseconds: (min * 60000 + sec * 1000).round()),
        text: text,
      ));
    }
    return out;
  }
}
