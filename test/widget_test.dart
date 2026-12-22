import 'package:flutter_test/flutter_test.dart';
import 'package:lume_mini/song.dart';

void main() {
  test('formato pelo tipo do arquivo', () {
    expect(formatOf('audio/flac'), 'FLAC');
    expect(formatOf('audio/mpeg'), 'MP3');
    expect(formatOf('audio/mp4'), 'M4A');
  });

  test('tempo', () {
    expect(clock(const Duration(seconds: 7)), '0:07');
    expect(clock(const Duration(seconds: 3725)), '1:02:05');
  });

  test('números do arquivo', () {
    expect(fileNumbers(rate: 44100, bits: 16, format: 'FLAC'), '16 bits, 44,1 kHz');
    expect(fileNumbers(rate: 48000, bits: 24, format: 'FLAC'), '24 bits, 48 kHz');
    expect(fileNumbers(bitrate: 320000, format: 'MP3'), '320 kbps');
  });

  test('artista desconhecido', () {
    final s = Song.fromMap(const {'id': 1, 'artist': '<unknown>', 'uri': 'content://x'});
    expect(s.artist, 'Artista desconhecido');
  });
}
