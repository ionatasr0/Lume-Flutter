import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'art.dart';
import 'dock.dart';
import 'icons.dart';
import 'look.dart';
import 'motion.dart';
import 'player.dart';
import 'player_screen.dart';
import 'queue_screen.dart';
import 'slide.dart';
import 'song_store.dart';
import 'theme.dart';
import 'tracks_screen.dart';

enum LumeTab {
  faixas('Faixas'),
  colecao('Coleção'),
  pastas('Pastas'),
  labs('Labs');

  const LumeTab(this.label);
  final String label;

  Glyph get glyph => switch (this) { faixas => Glyphs.note, colecao => Glyphs.disc, pastas => Glyphs.folder, labs => Glyphs.flask };
}

/// O corpo do app: as abas, a barra com o miniplayer e, por cima, o player e a fila.
class Shell extends StatefulWidget {
  const Shell({super.key, required this.player, required this.store});

  final LumePlayer player;
  final SongStore store;

  static ShellState of(BuildContext context) => context.findAncestorStateOfType<ShellState>()!;

  @override
  State<Shell> createState() => ShellState();
}

class ShellState extends State<Shell> with TickerProviderStateMixin, WidgetsBindingObserver {
  late final playerSlide = Slide(this, 'Abrir e fechar o player', enter: Motion.spring(0.88, 260), exit: Motion.spring(1, 380));
  late final queueSlide = Slide(this, 'Abrir e fechar a fila', enter: Motion.spring(0.88, 300), exit: Motion.spring(1, 400));
  late final _slides = Listenable.merge([playerSlide, queueSlide]);

  final pages = PageController();
  final tab = ValueNotifier(LumeTab.faixas);

  /// Telas abertas por cima das abas (busca, ajustes…).
  late final _depth = _Depth();
  final _navigator = GlobalKey<NavigatorState>();
  bool _jumping = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.player.nowId.addListener(_prepareArt);
    widget.store.load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    Artwork.coverSize = PlayerScreen.coverSize(context) * MediaQuery.devicePixelRatioOf(context);
  }

  @override
  void didHaveMemoryPressure() => Artwork.forget();

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.player.nowId.removeListener(_prepareArt);
    playerSlide.dispose();
    queueSlide.dispose();
    pages.dispose();
    super.dispose();
  }

  /// A capa e o fundo da próxima já ficam prontos: pular não espera imagem.
  void _prepareArt() {
    if (widget.player.nowId.value == null) {
      queueSlide.close();
      playerSlide.close();
      return;
    }
    Future<void>.delayed(const Duration(milliseconds: 900), () {
      if (!mounted) return;
      final next = widget.player.upcoming.firstOrNull;
      if (next != null) Artwork.prepare(next.song);
    });
  }

  void openPlayer() {
    if (widget.player.current != null) playerSlide.open();
  }

  void openPage(Widget page) => _navigator.currentState!.push(LiftRoute(page));

  void goTo(LumeTab to) {
    _navigator.currentState?.popUntil((r) => r.isFirst);
    if (tab.value == to) return;
    tab.value = to;
    _slidePages(to.index);
  }

  Future<void> _slidePages(int to) async {
    _jumping = true;
    // Aba longe: pula para a vizinha e só desliza o último passo, sem montar as do meio.
    final gap = to - pages.page!.round();
    if (gap.abs() > 1) pages.jumpToPage(to - gap.sign);
    await pages.animateToPage(to, duration: const Duration(milliseconds: 320), curve: Curves.fastOutSlowIn);
    if (tab.value.index == to) _jumping = false;
  }

  bool get _canLeave => !queueSlide.isOpen && !playerSlide.isOpen && _depth.count.value == 0 && tab.value == LumeTab.faixas;

  void _back() {
    if (queueSlide.isOpen) {
      queueSlide.close();
    } else if (playerSlide.isOpen) {
      playerSlide.close();
    } else if (_depth.count.value > 0) {
      _navigator.currentState!.maybePop();
    } else {
      goTo(LumeTab.faixas);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.c;
    return ListenableBuilder(
      listenable: Listenable.merge([_slides, _depth.count, tab]),
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        // Ícones do sistema escuros no tema claro, menos com o player ou a fila (sempre escuros) por cima.
        value: (c.light && !playerSlide.isOpen && !queueSlide.isOpen ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light).copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarContrastEnforced: false,
          systemNavigationBarIconBrightness: c.light && !playerSlide.isOpen && !queueSlide.isOpen ? Brightness.dark : Brightness.light,
        ),
        child: PopScope(canPop: _canLeave, onPopInvokedWithResult: (left, _) => left ? null : _back(), child: child!),
      ),
      child: Scaffold(
        backgroundColor: c.bg,
        resizeToAvoidBottomInset: false,
        body: Stack(
          fit: StackFit.expand,
          children: [
            ListenableBuilder(
              listenable: _slides,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // Quem cuida do botão voltar é o PopScope de cima.
                  NotificationListener<NavigationNotification>(
                    onNotification: (_) => true,
                    child: Navigator(key: _navigator, observers: [_depth], onGenerateRoute: (_) => LiftRoute(_tabs())),
                  ),
                  Align(alignment: Alignment.bottomCenter, child: RepaintBoundary(child: ValueListenableBuilder(valueListenable: _depth.count, builder: (context, depth, _) => Dock(player: widget.player, showTabs: depth == 0)))),
                ],
              ),
              builder: (context, child) {
                final covered = playerSlide.covering || queueSlide.covering;
                final busy = playerSlide.isOpen || queueSlide.isOpen;
                return Offstage(offstage: covered, child: TickerMode(enabled: !covered, child: IgnorePointer(ignoring: busy, child: child)));
              },
            ),
            Tinted(
              palette: Look.now.dark,
              child: ValueListenableBuilder(
                valueListenable: widget.player.nowId,
                builder: (context, id, _) => id == null
                    ? const SizedBox.shrink()
                    : Stack(
                        fit: StackFit.expand,
                        children: [
                          ListenableBuilder(
                            listenable: queueSlide,
                            child: SlideOver(slide: playerSlide, child: PlayerScreen(player: widget.player, slide: playerSlide, openQueue: queueSlide.open)),
                            builder: (context, child) => Offstage(offstage: queueSlide.covering, child: TickerMode(enabled: !queueSlide.covering, child: child!)),
                          ),
                          SlideOver(slide: queueSlide, child: QueueScreen(player: widget.player, slide: queueSlide)),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabs() => PageView(
        controller: pages,
        allowImplicitScrolling: true,
        onPageChanged: (i) {
          if (!_jumping) tab.value = LumeTab.values[i];
        },
        children: [
          TracksScreen(player: widget.player, store: widget.store),
          const _Soon('Coleção', 'Álbuns e artistas chegam na etapa 3.'),
          const _Soon('Pastas', 'As pastas chegam na etapa 3.'),
          const _Soon('Labs', 'Equalizador, slowed, nightcore e bit perfect chegam na etapa 5.'),
        ],
      );
}

/// Conta as telas abertas por cima das abas.
class _Depth extends NavigatorObserver {
  final count = ValueNotifier(0);

  // O navegador avisa no meio da montagem; quem escuta só pode mudar depois.
  void _add(int by) => WidgetsBinding.instance.addPostFrameCallback((_) => count.value += by);

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute != null) _add(1);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _add(-1);
  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _add(-1);
}

/// Abrindo, a tela sobe de leve e aparece; voltando, desce e some.
class LiftRoute extends PageRouteBuilder<void> {
  LiftRoute(Widget page)
      : super(
          transitionDuration: const Duration(milliseconds: 420),
          reverseTransitionDuration: const Duration(milliseconds: 200),
          pageBuilder: (context, _, _) => ColoredBox(color: context.c.bg, child: Material(type: MaterialType.transparency, child: page)),
          transitionsBuilder: (context, animation, _, child) => FadeTransition(
            opacity: CurvedAnimation(parent: animation, curve: const Interval(0, 0.52, curve: Curves.fastOutSlowIn), reverseCurve: Curves.linear),
            child: SlideTransition(
              position: CurvedAnimation(parent: animation, curve: _lift, reverseCurve: Curves.fastOutSlowIn).drive(Tween(begin: const Offset(0, 1 / 14), end: Offset.zero)),
              child: child,
            ),
          ),
        );

  static final _lift = SpringCurve(Motion.soft, 0.42);
}

/// Aba que ainda não chegou nesta versão de teste.
class _Soon extends StatelessWidget {
  const _Soon(this.title, this.text);

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(height: 44, child: Align(alignment: Alignment.centerLeft, child: Text(title, style: context.c.pageTitle))),
              const SizedBox(height: 16),
              Text(text, style: context.c.small),
            ],
          ),
        ),
      );
}
