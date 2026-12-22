import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lume_mini/icons.dart';
import 'package:lume_mini/look.dart';
import 'package:lume_mini/song.dart';
import 'package:lume_mini/tracks_screen.dart';

void main() {
  test('tempo', () {
    expect(clock(const Duration(seconds: 7)), '0:07');
    expect(clock(const Duration(seconds: 3725)), '1:02:05');
  });

  test('linha do arquivo só diz o que se sabe', () {
    const flac = Song(id: 1, title: '', artist: '', albumId: 0, durationMs: 0, uri: '', format: 'FLAC', lossless: true);
    const m4a = Song(id: 1, title: '', artist: '', albumId: 0, durationMs: 0, uri: '', format: 'AAC', m4a: true);
    const mp3 = Song(id: 1, title: '', artist: '', albumId: 0, durationMs: 0, uri: '', format: 'MP3');
    expect(fileLine(flac, null), 'FLAC, sem perdas');
    expect(fileLine(m4a, null), 'M4A');
    expect(fileLine(mp3, null), 'MP3, com compressão');
    expect(fileLine(flac, (codec: 'FLAC', bits: 16, rate: 44100)), 'FLAC, 16 bits, 44,1 kHz');
    expect(fileLine(flac, (codec: 'FLAC', bits: 24, rate: 48000)), 'FLAC, 24 bits, 48 kHz');
    expect(fileLine(m4a, (codec: 'ALAC', bits: 16, rate: 44100)), 'ALAC, 16 bits, 44,1 kHz');
    expect(fileLine(mp3, (codec: 'MP3', bits: 16, rate: 44100)), 'MP3, 44,1 kHz');
    expect(fileLine(m4a, (codec: 'HE-AAC', bits: 16, rate: 22050)), 'HE-AAC, com compressão');
    expect(khz(22050), '22,05 kHz');
  });

  test('nome curto do fone', () {
    expect(shortOutput('HUAWEI FreeBuds SE 5 MAX'), 'FreeBuds SE 5 MAX');
    expect(shortOutput('JBL GO 4'), 'JBL GO 4');
    expect(shortOutput('Alguma Caixa Muito Grande'), 'Alguma Caixa Muito Grande');
  });

  test('busca sem acento', () => expect(fold('Canção É Ñ'), 'cancao e n'));

  test('organizar', () {
    Song s(int id, String title, int added, int year) => Song(id: id, title: title, artist: '', albumId: 0, durationMs: 0, uri: '', added: added, year: year);
    final songs = [s(1, 'beta', 30, 2001), s(2, '"Alfa"', 10, 2003), s(3, 'Gama', 20, 2002)];
    List<int> ids(SongSort sort, bool down) => [for (final x in arrange(songs, sort, descending: down)) x.id];
    expect(ids(SongSort.nome, false), [2, 1, 3]);
    expect(ids(SongSort.recentes, true), [1, 3, 2]);
    expect(ids(SongSort.ano, true), [2, 3, 1]);
  });

  test('todos os ícones têm desenho dentro do quadrado', () {
    for (final g in [
      Glyphs.note, Glyphs.disc, Glyphs.folder, Glyphs.flask, Glyphs.search, Glyphs.sliders, Glyphs.play, Glyphs.pause, Glyphs.next, Glyphs.previous,
      Glyphs.shuffle, Glyphs.repeat, Glyphs.repeatOne, Glyphs.heart, Glyphs.heartFilled, Glyphs.more, Glyphs.moreVert, Glyphs.back, Glyphs.chevronDown,
      Glyphs.chevronRight, Glyphs.queue, Glyphs.timer, Glyphs.grip, Glyphs.close, Glyphs.wave, Glyphs.lyrics, Glyphs.refresh, Glyphs.grid, Glyphs.rows,
      Glyphs.playNext, Glyphs.addQueue, Glyphs.headphones, Glyphs.speaker, Glyphs.file,
    ]) {
      final box = g.stroke.getBounds().expandToInclude(g.hasFill ? g.fill.getBounds() : g.stroke.getBounds());
      expect(box.longestSide, greaterThan(8));
      expect(const Rect.fromLTRB(0, 0, 24, 24).contains(box.center), isTrue);
    }
  });

  test('artista desconhecido', () {
    final s = Song.fromMap(const {'id': 1, 'artist': '<unknown>', 'uri': 'content://x'});
    expect(s.artist, 'Artista desconhecido');
  });
}
