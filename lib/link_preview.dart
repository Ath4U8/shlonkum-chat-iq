import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

/// Safe link handling for chat messages.
///
/// Only http/https links with a real host and no embedded credentials are
/// tappable. Preview cards never fetch the linked page (that would leak the
/// reader's IP to a sender-chosen server and slow the chat list); known
/// providers get a branded card, and YouTube additionally shows its public
/// thumbnail for a strictly validated video id.

final RegExp _urlPattern = RegExp(
  r'(?:https?://|www\.)[^\s<>"'
  "'"
  r']+',
  caseSensitive: false,
);

const String _trailingPunctuation = '.,;:!?،؛؟…';

// Hidden direction/control marks can make a link display as a different
// destination than it opens (BiDi spoofing); such links are never tappable.
final RegExp _bidiControls = RegExp(
  '[\u202A-\u202E\u2066-\u2069\u200E\u200F]',
);

class ChatLink {
  const ChatLink(this.start, this.end, this.uri);
  final int start;
  final int end;
  final Uri uri;
}

Uri? _safeUri(String raw) {
  if (_bidiControls.hasMatch(raw)) return null;
  var text = raw;
  while (text.isNotEmpty &&
      _trailingPunctuation.contains(text[text.length - 1])) {
    text = text.substring(0, text.length - 1);
  }
  // Drop a closing bracket that has no matching opening bracket in the link.
  for (final pair in const [('(', ')'), ('[', ']'), ('{', '}')]) {
    while (text.endsWith(pair.$2) &&
        pair.$1.allMatches(text).length < pair.$2.allMatches(text).length) {
      text = text.substring(0, text.length - 1);
    }
  }
  if (text.isEmpty) return null;
  final uri = Uri.tryParse(
    text.toLowerCase().startsWith('www.') ? 'https://$text' : text,
  );
  if (uri == null) return null;
  if (uri.scheme != 'http' && uri.scheme != 'https') return null;
  // Embedded credentials are a classic phishing disguise; never open them.
  if (uri.userInfo.isNotEmpty) return null;
  if (!uri.host.contains('.')) return null;
  return uri;
}

List<ChatLink> findChatLinks(String text) {
  final links = <ChatLink>[];
  for (final match in _urlPattern.allMatches(text)) {
    final uri = _safeUri(match.group(0)!);
    if (uri == null) continue;
    // The visible span excludes trimmed trailing punctuation.
    var end = match.end;
    while (end > match.start &&
        _trailingPunctuation.contains(text[end - 1])) {
      end--;
    }
    links.add(ChatLink(match.start, end, uri));
  }
  return links;
}

Future<void> openChatLink(BuildContext context, Uri uri) async {
  var opened = false;
  try {
    opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    opened = false;
  }
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('تعذر فتح الرابط')),
    );
  }
}

/// Message text with tappable links; plain text renders exactly as before.
class LinkifiedMessageText extends StatefulWidget {
  const LinkifiedMessageText({
    super.key,
    required this.text,
    required this.style,
  });

  final String text;
  final TextStyle style;

  @override
  State<LinkifiedMessageText> createState() => _LinkifiedMessageTextState();
}

class _LinkifiedMessageTextState extends State<LinkifiedMessageText> {
  final List<TapGestureRecognizer> _recognizers = [];

  @override
  void dispose() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final links = findChatLinks(widget.text);
    if (links.isEmpty) return Text(widget.text, style: widget.style);
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();

    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final link in links) {
      if (link.start > cursor) {
        spans.add(TextSpan(text: widget.text.substring(cursor, link.start)));
      }
      final recognizer = TapGestureRecognizer()
        ..onTap = () => openChatLink(context, link.uri);
      _recognizers.add(recognizer);
      spans.add(
        TextSpan(
          text: widget.text.substring(link.start, link.end),
          style: const TextStyle(
            color: Color(0xFF0B57D0),
            decoration: TextDecoration.underline,
            decorationColor: Color(0xFF0B57D0),
          ),
          recognizer: recognizer,
          semanticsLabel: 'رابط ${link.uri.host}',
        ),
      );
      cursor = link.end;
    }
    if (cursor < widget.text.length) {
      spans.add(TextSpan(text: widget.text.substring(cursor)));
    }
    return Text.rich(TextSpan(style: widget.style, children: spans));
  }
}

class _Provider {
  const _Provider(this.name, this.icon, this.color);
  final String name;
  final IconData icon;
  final Color color;
}

_Provider? _providerFor(String host) {
  bool isHost(String domain) => host == domain || host.endsWith('.$domain');
  if (isHost('youtube.com') || isHost('youtu.be')) {
    return const _Provider('يوتيوب', Icons.play_circle_fill, Color(0xFFFF0000));
  }
  if (isHost('tiktok.com')) {
    return const _Provider('تيك توك', Icons.music_note, Color(0xFF111111));
  }
  if (isHost('instagram.com')) {
    return const _Provider(
        'انستغرام', Icons.camera_alt, Color(0xFFC13584));
  }
  if (isHost('facebook.com') || isHost('fb.watch')) {
    return const _Provider('فيسبوك', Icons.facebook, Color(0xFF1877F2));
  }
  if (isHost('x.com') || isHost('twitter.com')) {
    return const _Provider('إكس', Icons.alternate_email, Color(0xFF111111));
  }
  if (isHost('t.me') || isHost('telegram.me')) {
    return const _Provider('تيليغرام', Icons.send, Color(0xFF229ED9));
  }
  return null;
}

String? _youtubeVideoId(Uri uri) {
  String? candidate;
  if (uri.host == 'youtu.be' || uri.host.endsWith('.youtu.be')) {
    candidate = uri.pathSegments.isEmpty ? null : uri.pathSegments.first;
  } else if (uri.path == '/watch') {
    candidate = uri.queryParameters['v'];
  } else if (uri.pathSegments.length >= 2 &&
      const {'shorts', 'live', 'embed'}.contains(uri.pathSegments.first)) {
    candidate = uri.pathSegments[1];
  }
  if (candidate == null) return null;
  return RegExp(r'^[A-Za-z0-9_-]{11}$').hasMatch(candidate)
      ? candidate
      : null;
}

/// Small preview card for the first known-provider link in [text], or null.
/// No page is fetched; only a validated YouTube thumbnail is loaded.
Widget? chatLinkPreview(BuildContext context, String text) {
  for (final link in findChatLinks(text)) {
    final provider = _providerFor(link.uri.host.toLowerCase());
    if (provider == null) continue;
    final videoId = _youtubeVideoId(link.uri);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Semantics(
        button: true,
        label: 'فتح رابط ${provider.name}',
        child: InkWell(
          onTap: () => openChatLink(context, link.uri),
          borderRadius: BorderRadius.circular(10),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 260),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Colors.black12),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (videoId != null)
                  Image.network(
                    'https://i.ytimg.com/vi/$videoId/hqdefault.jpg',
                    height: 130,
                    fit: BoxFit.cover,
                    cacheWidth: 520,
                    errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                  ),
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(provider.icon, size: 20, color: provider.color),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              provider.name,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                            Text(
                              link.uri.host,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(Icons.open_in_new,
                          size: 15, color: Colors.black45),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
  return null;
}
