import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:video_play_url/core/constants/feed_type.dart';
import 'package:video_play_url/core/debug/performance_profiler.dart';
import 'package:video_play_url/core/network/circuit_breaker.dart';
import 'package:video_play_url/features/feed/domain/entities/feed_item.dart';
import 'package:video_play_url/features/feed/domain/repositories/feed_repository.dart';

/// Stub implementation — replace with Dio/GraphQL/Supabase calls.
class FeedRepositoryImpl implements FeedRepository {
  // Circuit breaker for network resilience
  final _circuitBreaker = CircuitBreaker(
    name: 'FeedRepository',
    failureThreshold: 5,
    failureWindow: const Duration(seconds: 30),
    cooldownDuration: const Duration(seconds: 60),
  );
  // ── Realistic Nepali content for text posts ─────────────────────────────
  static const _textPosts = [
    '🏔️ काठमाडौं उपत्यकामा आज बिहान कुहिरो लागेको थियो। तर दिउँसो पछि मौसम सफा भयो र हिमालको दृश्य अति सुन्दर देखियो। के तपाईंले पनि हेर्नुभयो?',
    '📢 वडा नम्बर ७ मा भोलि बिहान ६ बजेदेखि सफाई अभियान हुँदैछ। सबैलाई सहभागी हुन अनुरोध छ। 🧹 #CleanNepal #सफाईअभियान',
    '🍛 आज घरमा गुन्द्रुक-ढिँडो बनाएँ! के तपाईंको favourite नेपाली खाना के हो? कमेन्टमा भन्नुहोस् 👇',
    '💡 नेपालमा स्टार्टअप गर्ने सोच्दै हुनुहुन्छ भने, पहिलो कुरा — आफ्नो समस्या बुझ्नुहोस्। Solution पछि आउँछ। मेरो ५ वर्षको अनुभवबाट सिकेको सबैभन्दा ठूलो पाठ।',
    '🎵 आज फेरि "रेशम फिरिरी" सुनेँ। कतिपटक सुने पनि यो गीतले मन छुन्छ। नेपाली संगीतको जादू नै छुट्टै! 🇳🇵',
    '⚽ नेपाल vs बंगलादेश — कस्तो रोमाञ्चक खेल! अन्तिम मिनेटमा गोल हानेर जित्दा त रुँदै खुसी भएँ। 🎉 #NepaliFootball',
    '📚 पढ्न मन पर्ने साथीहरूलाई — "पल्पसा क्याफे" नपढेको भए अहिले नै पढ्नुस्। नेपाली साहित्यको उत्कृष्ट कृति।',
    '🌧️ पोखरामा वर्षा भइरहेको छ। फेवा तालको किनारमा बसेर चिया पिउँदा मन शान्त हुन्छ। कहिलेकाहीँ आफ्नो लागि समय निकाल्नु पर्छ।',
    '🏠 टोलमा नयाँ पार्क बन्दैछ! बच्चाहरूका लागि खेल्ने ठाउँ र बुढापाकाहरूका लागि बस्ने बेन्च। यही हो समुदायको विकास। 💪',
    '🎓 आज मेरो बहिनीले +2 पास गरिन्! परिवारमा खुसीयाली छ। मिहिनेत गरे सबै सम्भव छ। बधाई! 🎉🇳🇵',
  ];

  // ── Variety of HLS test streams ─────────────────────────────────────────
  static const _videoUrls = [
    'https://vz-541b69c7-c0b.b-cdn.net/686acc65-f651-4ee3-97ee-943cfdea2d7f/playlist.m3u8',
    'https://vz-541b69c7-c0b.b-cdn.net/81bfbad0-1655-4ffa-ba33-d70b65562a64/playlist.m3u8',
    'https://vz-541b69c7-c0b.b-cdn.net/d105cfdc-8a23-4f19-ac49-897fb2c27a95/playlist.m3u8',
    'https://vz-541b69c7-c0b.b-cdn.net/d693948d-9ba2-4ffe-90e4-4b1508eec641/playlist.m3u8',
  ];

  // ── Real thumbnails from Bunny.net CDN ──────────────────────────────────
  static const _videoThumbnails = [
    'https://vz-541b69c7-c0b.b-cdn.net/686acc65-f651-4ee3-97ee-943cfdea2d7f/thumbnail_9ea76146.jpg',
    'https://vz-541b69c7-c0b.b-cdn.net/81bfbad0-1655-4ffa-ba33-d70b65562a64/thumbnail_1717a57f.jpg',
    'https://vz-541b69c7-c0b.b-cdn.net/d105cfdc-8a23-4f19-ac49-897fb2c27a95/thumbnail.jpg',
    'https://vz-541b69c7-c0b.b-cdn.net/d693948d-9ba2-4ffe-90e4-4b1508eec641/thumbnail.jpg',
  ];

  static const _nepaliNames = [
    'रमेश श्रेष्ठ',
    'सुनिता गुरुङ',
    'बिकास थापा',
    'अनिता तामाङ',
    'प्रकाश राई',
    'सरिता महर्जन',
    'दीपक पौडेल',
    'कविता लामा',
    'सन्तोष अधिकारी',
    'मनिषा शाक्य',
    'राजेश बस्नेत',
    'सुमन मगर',
    'निरज भट्टराई',
    'पूजा जोशी',
    'अमित खड्का',
    'सुष्मा न्यौपाने',
    'बिनोद कार्की',
    'रेखा दाहाल',
    'सागर पन्थी',
    'गीता कँडेल',
  ];

  // ── Pre-computed aspect ratios for image posts ──────────────────────────
  static const _imageAspectRatios = [
    4.0 / 3.0, // 1.33 — landscape photo
    1.0, // 1.0  — square (Instagram-style)
    3.0 / 4.0, // 0.75 — portrait
    16.0 / 9.0, // 1.78 — wide landscape
  ];

  // ── Dominant colors (hex) for placeholder shimmer ──────────────────────
  static const _dominantColors = [
    '#2C5F2D', // forest green — mountain/nature
    '#97BC62', // moss green
    '#5B84B1', // sky blue
    '#8B5E3C', // earthy brown
    '#FC766A', // warm coral
    '#184A45', // deep teal
    '#F5E6CC', // cream/warm
    '#4A5568', // slate gray
  ];

  @override
  Future<FeedPage> fetchFeed({
    required FeedType type,
    String? cursor,
    int pageSize = 20,
  }) async {
    // Wrap with circuit breaker and timeout
    return await _circuitBreaker.execute(() async {
      return await _fetchFeedInternal(
        type: type,
        cursor: cursor,
        pageSize: pageSize,
      ).timeout(
        const Duration(seconds: 10),
        onTimeout: () => throw TimeoutException(
          'Feed fetch timeout after 10 seconds for ${type.value}',
        ),
      );
    });
  }

  Future<FeedPage> _fetchFeedInternal({
    required FeedType type,
    String? cursor,
    int pageSize = 20,
  }) async {
    return await PerformanceProfiler.timeAsync('feed_fetch', () async {
      // Simulate API latency
      await Future.delayed(const Duration(milliseconds: 800));

      final pageNum = int.tryParse(cursor ?? '0') ?? 0;

      // ── Worker: Generate items in a background thread/isolate ───────────
      // This prevents the UI from freezing while processing "JSON" (mock generation)
      final items = await compute(_generateIsolate, {
        'pageNum': pageNum,
        'pageSize': pageSize,
        'type': type.value,
      });

      return FeedPage(
        items: items,
        nextCursor: '${pageNum + 1}',
        hasMore: pageNum < 10, // cap at ~200 items for mock
      );
    }, arguments: {'type': type.value, 'page': cursor ?? '0'});
  }

  /// The heavy lifting function - runs on a separate thread
  static List<FeedItem> _generateIsolate(Map<String, dynamic> args) {
    final int pageNum = args['pageNum'];
    final int pageSize = args['pageSize'];
    final String typeValue = args['type'];

    return List.generate(pageSize, (i) {
      final globalIndex = pageNum * pageSize + i;
      final cycle = globalIndex % 4; // 0=video, 1=image, 2=text+image, 3=video
      final nameIndex = globalIndex % _nepaliNames.length;
      final postId = '${typeValue}_p${pageNum}_$i';

      switch (cycle) {
        // ── VIDEO POST ────────────────────────────────────────────────
        case 0:
        case 3:
          final videoSequenceIndex =
              (globalIndex ~/ 4) * 2 + (cycle == 3 ? 1 : 0);
          final vidIndex = videoSequenceIndex % _videoUrls.length;
          final videoUrl = _videoUrls[vidIndex];

          return FeedItem(
            id: postId,
            authorId: 'user_$nameIndex',
            authorName: _nepaliNames[nameIndex],
            authorAvatarUrl: 'https://i.pravatar.cc/150?img=${nameIndex + 1}',
            createdAt: DateTime.now().subtract(Duration(hours: globalIndex)),
            contentType: 'video',
            textContent: _videoCaption(globalIndex),
            videoUrl: videoUrl,
            videoThumbnailUrl: _videoThumbnails[vidIndex],
            videoDurationMs: 30000 + (globalIndex * 15000) % 180000,
            mediaAspectRatio: 16 / 9,
            dominantColor:
                _dominantColors[globalIndex % _dominantColors.length],
            likeCount: 42 + globalIndex * 7,
            commentCount: 5 + globalIndex * 2,
            shareCount: 2 + globalIndex,
          );

        // ── IMAGE POST ────────────────────────────────────────────────
        case 1:
          return FeedItem(
            id: postId,
            authorId: 'user_$nameIndex',
            authorName: _nepaliNames[nameIndex],
            authorAvatarUrl: 'https://i.pravatar.cc/150?img=${nameIndex + 1}',
            createdAt: DateTime.now().subtract(Duration(hours: globalIndex)),
            contentType: 'image',
            textContent: _imageCaption(globalIndex),
            imageUrls: [
              'https://picsum.photos/seed/img_${postId.hashCode.abs()}/640/480',
            ],
            mediaAspectRatio:
                _imageAspectRatios[globalIndex % _imageAspectRatios.length],
            dominantColor:
                _dominantColors[(globalIndex + 3) % _dominantColors.length],
            likeCount: 28 + globalIndex * 5,
            commentCount: 3 + globalIndex,
            shareCount: 1 + globalIndex,
          );

        // ── TEXT + IMAGE POST ─────────────────────────────────────────
        default:
          return FeedItem(
            id: postId,
            authorId: 'user_$nameIndex',
            authorName: _nepaliNames[nameIndex],
            authorAvatarUrl: 'https://i.pravatar.cc/150?img=${nameIndex + 1}',
            createdAt: DateTime.now().subtract(Duration(hours: globalIndex)),
            contentType: 'image',
            textContent: _textPosts[globalIndex % _textPosts.length],
            imageUrls: [
              'https://picsum.photos/seed/mix_${postId.hashCode.abs()}/640/480',
            ],
            mediaAspectRatio:
                _imageAspectRatios[(globalIndex + 1) %
                    _imageAspectRatios.length],
            dominantColor:
                _dominantColors[(globalIndex + 5) % _dominantColors.length],
            likeCount: 15 + globalIndex * 3,
            commentCount: 8 + globalIndex * 2,
            shareCount: globalIndex,
          );
      }
    });
  }

  // ── Caption generators ──────────────────────────────────────────────────

  static String _videoCaption(int index) {
    const captions = [
      '🎥 हेर्नुहोस् — आज बिहानको सुन्दर दृश्य!',
      '📹 यो भिडियो हेरेर तपाईंको दिन राम्रो होस्!',
      '🎬 नेपालको सुन्दरता — एक झलक',
      '🏔️ हिमालको यो दृश्य मनमोहक छ!',
      '🌅 सूर्योदयको अद्भुत क्षण',
      '🎥 टोलको उत्सव — हेर्नुहोस् रमाइलो!',
    ];
    return captions[index % captions.length];
  }

  static String _imageCaption(int index) {
    const captions = [
      '📸 आजको फोटो — के तपाईंलाई मन पर्यो?',
      '🌸 बगैंचामा फूल फुलेको देख्दा मन खुसी हुन्छ!',
      '🍜 आजको खाना — थुक्पा! 🤤',
      '🏕️ Weekend मा ट्रेकिङ गयौं — कस्तो मजा!',
      '🎨 मेरो छोरीले बनाएको चित्र — कलाकार!',
      '📷 पुरानो काठमाडौंको यो तस्वीर हेर्नुस्',
    ];
    return captions[index % captions.length];
  }
}
