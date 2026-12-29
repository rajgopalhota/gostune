import 'dart:ui';

class YouTubeClientProfile {
  final String clientName;
  final String clientVersion;
  final String apiKey;
  final String userAgent;
  final String? osVersion;
  final String? referer;

  const YouTubeClientProfile({
    required this.clientName,
    required this.clientVersion,
    required this.apiKey,
    required this.userAgent,
    this.osVersion,
    this.referer,
  });

  Map<String, dynamic> toContext({
    required String gl,
    required String hl,
    required String visitorData,
    String? thirdPartyEmbedUrl,
  }) {
    return {
      'client': {
        'clientName': clientName,
        'clientVersion': clientVersion,
        if (osVersion != null) 'osVersion': osVersion,
        'gl': gl,
        'hl': hl,
        'visitorData': visitorData,
      },
      if (thirdPartyEmbedUrl != null)
        'thirdParty': {'embedUrl': thirdPartyEmbedUrl},
    };
  }

  static const webRemix = YouTubeClientProfile(
    clientName: 'WEB_REMIX',
    clientVersion: '1.20240724.01.00',
    apiKey: 'AIzaSyC9XL3ZjWddXya6X74dJoCTL-WEYFDNX30',
    userAgent:
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36',
    referer: 'https://music.youtube.com/',
  );

  static const ios = YouTubeClientProfile(
    clientName: 'IOS',
    clientVersion: '19.29.1',
    apiKey: 'AIzaSyB-63vPrdThhKuerbB2N_l7Kwwcxj6yUAc',
    userAgent:
        'com.google.ios.youtube/19.29.1 (iPhone16,2; U; CPU iOS 17_5_1 like Mac OS X;)',
    osVersion: '17.5.1.21F90',
  );

  static const tvHtml5 = YouTubeClientProfile(
    clientName: 'TVHTML5_SIMPLY_EMBEDDED_PLAYER',
    clientVersion: '2.0',
    apiKey: 'AIzaSyDCU8hByM-4DrUqRUYnGn-3llEO78bcxq8',
    userAgent:
        'Mozilla/5.0 (PlayStation 4 5.55) AppleWebKit/601.2 (KHTML, like Gecko)',
  );

  static String defaultCountryCode() {
    final code = PlatformDispatcher.instance.locale.countryCode;
    return (code != null && code.isNotEmpty) ? code : 'IN';
  }

  static String defaultLanguageCode() {
    final lang = PlatformDispatcher.instance.locale.languageCode;
    return lang.isNotEmpty ? lang : 'en';
  }
}
