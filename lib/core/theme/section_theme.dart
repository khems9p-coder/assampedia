import 'package:flutter/material.dart';

import '../app_scope.dart';
import 'app_theme.dart';

/// The colour of each part of the app, matching its tile on Home.
abstract final class SectionColors {
  static const learn = Color(0xFF1E7A46);
  static const exams = Color(0xFF1F6FB2);
  static const courses = Color(0xFF0E6E86);
  static const practice = Color(0xFFB3266B);
  static const mock = Color(0xFFC0392B);
  static const jobs = Color(0xFF00796B);
  static const news = Color(0xFFB85C00);
  static const careers = Color(0xFF6A3FB5);
  static const dictionary = Color(0xFF3949AB);
  static const saved = Color(0xFF6D4C41);
  static const premium = Color(0xFF8A5300);
}

/// Paints [child] (its top bar, tabs and buttons) in a section's colour.
class SectionTheme extends StatelessWidget {
  const SectionTheme({super.key, required this.color, required this.child});
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Theme(data: AppTheme.section(color, Theme.of(context).brightness), child: child);
}

/// Screens that have their own buttons at the bottom (a running quiz or mock
/// test) implement this to hide the Back / Forward bar.
abstract interface class NoNavBar {}

/// Opens a screen in the same colours as the screen it was opened from, with
/// a Back / Forward bar at the bottom.
class SectionRoute<T> extends MaterialPageRoute<T> {
  SectionRoute(BuildContext from, {required super.builder, super.settings}) : _theme = Theme.of(from);
  SectionRoute._again(this._theme, {required super.builder});
  final ThemeData _theme;
  bool _hasBar = true;

  @override
  Widget buildContent(BuildContext context) {
    final page = builder(context);
    _hasBar = page is! NoNavBar;
    return Theme(data: _theme, child: _hasBar ? _WithNavBar(child: page) : page);
  }
}

/// Remembers the screens the reader went back from, so Forward can open
/// them again, like in a web browser. Opening any new screen clears it.
class NavHistory extends NavigatorObserver with ChangeNotifier {
  NavHistory._();
  static final instance = NavHistory._();

  final _forward = <SectionRoute<dynamic>>[];
  bool _reopening = false;

  bool get canGoForward => _forward.isNotEmpty;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (route is SectionRoute && route._hasBar) {
      _forward.add(route);
      if (_forward.length > 20) _forward.removeAt(0);
      notifyListeners();
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    // Dialogs and pop-up sheets don't count as new screens.
    if (_reopening || route is! PageRoute || _forward.isEmpty) return;
    _forward.clear();
    notifyListeners();
  }

  /// Opens the screen the reader last went back from.
  void goForward(NavigatorState navigator) {
    if (_forward.isEmpty) return;
    final last = _forward.removeLast();
    _reopening = true;
    try {
      navigator.push(SectionRoute<dynamic>._again(last._theme, builder: last.builder));
    } finally {
      _reopening = false;
    }
    notifyListeners();
  }

  /// Forgets everything (used by tests).
  @visibleForTesting
  void reset() => _forward.clear();
}

/// Puts the Back / Forward bar under a screen. Hidden while typing.
class _WithNavBar extends StatelessWidget {
  const _WithNavBar({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    if (media.viewInsets.bottom > 0) return child;
    return Column(
      children: [
        Expanded(child: MediaQuery.removePadding(context: context, removeBottom: true, child: child)),
        const BackForwardBar(),
      ],
    );
  }
}

/// A slim bar with Back on the left and Forward on the right.
class BackForwardBar extends StatelessWidget {
  const BackForwardBar({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final s = context.s;
    final history = NavHistory.instance;
    const style = TextStyle(fontWeight: FontWeight.w600, fontSize: 15);
    return Material(
      color: scheme.surfaceContainerLowest,
      child: DecoratedBox(
        decoration: BoxDecoration(border: Border(top: BorderSide(color: scheme.outlineVariant))),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 52,
            child: Row(
              children: [
                const SizedBox(width: 8),
                TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: scheme.onSurface),
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.arrow_back_ios_new, size: 18),
                  label: Text(s.back, style: style),
                ),
                const Spacer(),
                ListenableBuilder(
                  listenable: history,
                  builder: (context, _) => TextButton(
                    style: TextButton.styleFrom(foregroundColor: scheme.onSurface),
                    onPressed: history.canGoForward ? () => history.goForward(Navigator.of(context)) : null,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(s.forward, style: style),
                        const SizedBox(width: 8),
                        const Icon(Icons.arrow_forward_ios, size: 18),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
