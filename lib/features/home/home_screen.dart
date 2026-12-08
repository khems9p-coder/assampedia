import 'package:flutter/material.dart';

import '../../core/theme/section_theme.dart';

import '../../core/app_scope.dart';
import '../../core/i18n/app_lang.dart';
import '../../core/widgets/line_art.dart';
import '../../core/widgets/profile_photo.dart';
import '../../data/jobs_models.dart';
import '../dictionary/dictionary_screen.dart';
import '../jobs/vacancy_detail_screen.dart';
import '../jobs/vacancy_widgets.dart';
import 'home_drawer.dart';
import '../notifications/notifications_screen.dart';
import '../practice/daily_question_card.dart';
import '../premium/paywall_screen.dart';
import '../reader/reader_screen.dart';
import '../saved/saved_screen.dart';
import '../search/search_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.openTab});

  /// Switches the bottom bar to another tab (see [Tabs]).
  final ValueChanged<int> openTab;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<String>? _last;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadLast();
    _jobsChecked ??= _checkJobs();
  }

  Future<void>? _jobsChecked;

  /// The soonest-closing open vacancies, for the "Latest jobs" list.
  List<Vacancy> _jobs = const [];

  /// Loads the vacancies so the bell can show how many are new.
  Future<void> _checkJobs() async {
    final services = context.services;
    try {
      final all = await services.content?.vacancies();
      if (all == null) return;
      services.notifications.updateJobs(all);
      final open = [
        for (final v in all)
          if (v.status().canApply) v,
      ]..sort((a, b) => a.closingDate.compareTo(b.closingDate));
      if (mounted) setState(() => _jobs = open.take(3).toList());
    } catch (_) {
      // No internet: the bell just shows no count.
    }
  }

  Future<void> _loadLast() async {
    final last = await context.services.lastChapter();
    if (mounted) setState(() => _last = last);
  }

  void _push(Widget screen) => Navigator.of(context).push(SectionRoute(context, builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final lang = context.lang;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final name = (context.services.auth.profile?.fullName ?? '').trim();

    void openLast() =>
        Navigator.of(context).push(SectionRoute(context, builder: (_) => ReaderScreen(contentId: _last![0]))).then((_) => _loadLast());

    Widget roundButton(String tooltip, Widget icon, VoidCallback onTap) => Padding(
      padding: const EdgeInsets.only(left: 8),
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: scheme.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: scheme.outlineVariant),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: SizedBox(width: 42, height: 42, child: Center(child: icon)),
          ),
        ),
      ),
    );

    return Scaffold(
      drawer: HomeDrawer(openTab: widget.openTab),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _loadLast,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
                children: [
                  // Top row: menu + logo + name, then search, bell and language.
                  Row(
                    children: [
                      Builder(
                        builder: (context) => InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => Scaffold.of(context).openDrawer(),
                          child: Semantics(
                            label: s.openMenu,
                            button: true,
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Row(
                                children: [
                                  Image.asset('assets/brand/logo.png', width: 34, height: 34),
                                  const SizedBox(width: 10),
                                  const Text('ASSAMPEDIA', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 17, letterSpacing: 0.8)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const Spacer(),
                      roundButton(s.search, const Icon(Icons.search, size: 22), () => _push(const SearchScreen())),
                      ListenableBuilder(
                        listenable: context.services.notifications,
                        builder: (context, _) {
                          final count = context.services.notifications.newJobCount;
                          return roundButton(
                            count == 0 ? s.notifications : '${s.notifications}: ${s.newJobsCount(count)}',
                            Badge(
                              isLabelVisible: count > 0,
                              label: Text(count > 9 ? '9+' : '$count'),
                              child: const Icon(Icons.notifications_outlined, size: 22),
                            ),
                            () => _push(const NotificationsScreen()),
                          );
                        },
                      ),
                      roundButton(
                        s.switchLanguage,
                        Text(lang.other == AppLang.assamese ? 'অ' : 'A', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                        () => context.services.language.set(lang.other),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                          Text(
                            name.isEmpty ? s.helloNoName : s.hello(name),
                            style: theme.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 2),
                          Text(s.helloSub, style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                          ],
                        ),
                      ),
                      if (context.services.auth.isSignedIn)
                        InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => widget.openTab(Tabs.me),
                          child: const ProfilePhoto(radius: 24),
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  // One clear next step: carry on reading, or start.
                  _NextStepCard(
                    label: _last == null ? null : s.continueLearning,
                    title: _last == null ? s.startHereTitle : (lang.code == 'as' ? _last![1] : _last![2]),
                    subtitle: _last == null ? s.startHereSub : null,
                    button: _last == null ? s.slideLearnCta : s.resumeReading,
                    onTap: _last == null ? () => widget.openTab(Tabs.learn) : openLast,
                  ),
                  const SizedBox(height: 16),
                  // A small daily habit: one question a day.
                  const DailyQuestionCard(),
                  ListenableBuilder(
                    listenable: context.services.premium,
                    builder: (context, _) => context.services.premium.isPremium
                        ? const SizedBox.shrink()
                        : Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: _PremiumCard(onTap: () => _push(const PaywallScreen())),
                          ),
                  ),
                  if (_jobs.isNotEmpty) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Text(s.latestJobs, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                        ),
                        TextButton(onPressed: () => widget.openTab(Tabs.jobs), child: Text(s.seeAll)),
                      ],
                    ),
                    for (final v in _jobs)
                      VacancyCard(
                        vacancy: v,
                        onTap: () => _push(VacancyDetailScreen(vacancy: v)),
                      ),
                    const SizedBox(height: 12),
                  ],
                  // Handy tools that have no tab of their own.
                  Row(
                    children: [
                      Expanded(
                        child: _ToolButton(icon: Icons.translate, label: s.dictionary, onTap: () => _push(const DictionaryScreen())),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _ToolButton(icon: Icons.bookmarks_outlined, label: s.saved, onTap: () => _push(const SavedScreen())),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The big black card at the top of Home: the one thing to do next.
class _NextStepCard extends StatelessWidget {
  const _NextStepCard({this.label, required this.title, this.subtitle, required this.button, required this.onTap});
  final String? label;
  final String title;
  final String? subtitle;
  final String button;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final muted = scheme.onPrimary.withValues(alpha: 0.7);
    return Material(
      color: scheme.primary,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 16, 18),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (label != null) Text(label!, style: theme.textTheme.labelLarge?.copyWith(color: muted)),
                    if (label != null) const SizedBox(height: 4),
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleLarge?.copyWith(color: scheme.onPrimary, fontWeight: FontWeight.w700),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 4),
                      Text(subtitle!, style: theme.textTheme.bodyMedium?.copyWith(color: muted)),
                    ],
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                      decoration: BoxDecoration(color: scheme.onPrimary, borderRadius: BorderRadius.circular(999)),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            button,
                            style: TextStyle(color: scheme.primary, fontWeight: FontWeight.w700, fontSize: 14),
                          ),
                          const SizedBox(width: 6),
                          Icon(Icons.arrow_forward, size: 18, color: scheme.primary),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.auto_stories_outlined, size: 64, color: scheme.onPrimary.withValues(alpha: 0.25)),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small white button with an icon, for Dictionary and Saved.
class _ToolButton extends StatelessWidget {
  const _ToolButton({required this.icon, required this.label, required this.onTap});
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Icon(icon, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

/// A soft gold card with a line drawing that leads to Premium.
class _PremiumCard extends StatelessWidget {
  const _PremiumCard({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.tertiaryContainer,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 12, 16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.premium, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(s.slidePremium, style: theme.textTheme.bodySmall?.copyWith(color: scheme.onTertiaryContainer)),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(999)),
                      child: Text(
                        s.slidePremiumCta,
                        style: TextStyle(color: scheme.onPrimary, fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const LineArtView(LineArt.town, height: 88),
            ],
          ),
        ),
      ),
    );
  }
}
