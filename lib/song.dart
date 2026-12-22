/// Uma música do aparelho.
class Song {
  const Song({
    required this.id,
    required this.title,
    required this.artist,
    required this.albumId,
    required this.durationMs,
    required this.mime,
    required this.uri,
    this.modified = 0,
  });

  final int id;
  final String title;
  final String artist;
  final int albumId;
  final int durationMs;
  final String mime;
  final String uri;
  final int modified;

  factory Song.fromMap(Map<Object?, Object?> m) {
    final artist = (m['artist'] as String?) ?? '';
    return Song(
      id: (m['id'] as num).toInt(),
      title: (m['title'] as String?) ?? 'Sem título',
      artist: artist.isEmpty || artist == '<unknown>' ? 'Artista desconhecido' : artist,
      albumId: (m['albumId'] as num?)?.toInt() ?? 0,
      durationMs: (m['durationMs'] as num?)?.toInt() ?? 0,
      mime: (m['mime'] as String?) ?? '',
      uri: m['uri'] as String,
      modified: (m['modified'] as num?)?.toInt() ?? 0,
    );
  }

  String get format => formatOf(mime);
}

String formatOf(String mime) {
  final sub = mime.toLowerCase().split('/').last;
  switch (sub) {
    case 'mpeg':
    case 'mp3':
      return 'MP3';
    case 'flac':
    case 'x-flac':
      return 'FLAC';
    case 'mp4':
    case 'm4a':
    case 'x-m4a':
      return 'M4A';
    case 'aac':
    case 'aac-adts':
      return 'AAC';
    case 'ogg':
      return 'OGG';
    case 'opus':
      return 'OPUS';
    case 'wav':
    case 'x-wav':
      return 'WAV';
    default:
      return sub.replaceFirst('x-', '').toUpperCase();
  }
}

String clock(Duration d) {
  final s = d.isNegative ? 0 : d.inSeconds;
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final ss = (s % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$ss' : '$m:$ss';
}

/// "16 bits, 44,1 kHz" ou "320 kbps", conforme o que o Android souber dizer.
String fileNumbers({int? rate, int? bits, int? bitrate, required String format}) {
  final lossless = format == 'FLAC' || format == 'WAV';
  final parts = <String>[];
  if (lossless && bits != null && bits > 0) parts.add('$bits bits');
  if (lossless && rate != null && rate > 0) {
    final khz = rate / 1000;
    final text = rate % 1000 == 0 ? khz.toStringAsFixed(0) : khz.toStringAsFixed(1);
    parts.add('${text.replaceAll('.', ',')} kHz');
  }
  if (parts.isEmpty && bitrate != null && bitrate > 0) {
    parts.add('${(bitrate / 1000).round()} kbps');
  }
  return parts.join(', ');
}
