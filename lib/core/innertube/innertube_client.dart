import 'dart:ui';

class YouTubeClientProfile {
  final String clientName;
  final String clientId;
  final String clientVersion;
  final String apiKey;
  final String userAgent;
  final String? osVersion;
  final int? androidSdkVersion;
  final String? referer;

  const YouTubeClientProfile({
    required this.clientName,
    required this.clientId,
    required this.clientVersion,
    required this.apiKey,
    required this.userAgent,
    this.osVersion,
    this.androidSdkVersion,
    this.referer,
  });

  Map<String, dynamic> toContext({
    required String gl,
    required String hl,
    String? visitorData,
    String? thirdPartyEmbedUrl,
  }) {
    return {
      'client': {
        'clientName': clientName,
        'clientVersion': clientVersion,
        if (osVersion != null) 'osVersion': osVersion,
        if (androidSdkVersion != null) 'androidSdkVersion': androidSdkVersion,
        'gl': gl,
        'hl': hl,
        if (visitorData != null && visitorData.isNotEmpty) 'visitorData': visitorData,
      },
      if (thirdPartyEmbedUrl != null)
        'thirdParty': {'embedUrl': thirdPartyEmbedUrl},
    };
  }

  static const webRemix = YouTubeClientProfile(
    clientName: 'WEB_REMIX',
    clientId: '67',
    clientVersion: '1.20261214.01.00',
    apiKey: 'AIzaSyC9XL3ZjWddXya6X74dJoCTL-WEYFDNX30',
    userAgent:
        'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
    referer: 'https://music.youtube.com/',
  );

  static const ios = YouTubeClientProfile(
    clientName: 'IOS',
    clientId: '5',
    clientVersion: '20.10.4',
    apiKey: 'AIzaSyB-63vPrdThhKuerbB2N_l7Kwwcxj6yUAc',
    userAgent:
        'com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 like Mac OS X;)',
    osVersion: '18.3.2.22D82',
  );

  static const android = YouTubeClientProfile(
    clientName: 'ANDROID',
    clientId: '3',
    clientVersion: '20.10.38',
    apiKey: 'AIzaSyAO_FJ2SlqU8Q4STEHLGCilw_Y9_11qcW8',
    userAgent: 'com.google.android.youtube/20.10.38 (Linux; U; Android 14) gzip',
    androidSdkVersion: 34,
  );

  static const tvHtml5 = YouTubeClientProfile(
    clientName: 'TVHTML5_SIMPLY_EMBEDDED_PLAYER',
    clientId: '85',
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
