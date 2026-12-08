import 'package:flutter/material.dart';

import '../../core/theme/section_theme.dart';

import '../../core/app_scope.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/line_art.dart' show PillTabBar;
import '../../data/models.dart';
import '../exams/exams_screen.dart';
import '../search/search_screen.dart';
import '../study/study_screen.dart';
import 'chapter_list_screen.dart';

/// The Learn tab: everything to read, in one place.
/// Assam GK chapters, exam syllabuses, free material and Premium courses.
class LearnScreen extends StatelessWidget {
  const LearnScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Text(s.navLearn),
          actions: [
            IconButton(
              tooltip: s.search,
              icon: const Icon(Icons.search),
              onPressed: () => Navigator.of(context).push(SectionRoute(context, builder: (_) => const SearchScreen())),
            ),
            const Padding(padding: EdgeInsets.only(right: 8), child: LanguageSwitch()),
          ],
          bottom: PillTabBar(labels: [s.gridGk, s.examsTab, s.tabFree, s.tabPremium]),
        ),
        body: TabBarView(
          children: [
            const GkCategoryList(),
            ChapterSectionList(section: 'exam', intro: s.examsIntro),
            const StudyMaterialTab(premium: false),
            const StudyMaterialTab(premium: true),
          ],
        ),
      ),
    );
  }
}

/// All Assam GK categories.
class GkCategoryList extends StatefulWidget {
  const GkCategoryList({super.key});

  @override
  State<GkCategoryList> createState() => _GkCategoryListState();
}

class _GkCategoryListState extends State<GkCategoryList> with AutomaticKeepAliveClientMixin {
  Future<List<Category>>? _cats;

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _cats ??= context.services.content?.categories();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final s = context.s;
    return _cats == null
        ? Center(child: Text(s.notConnected))
        : FutureBuilder<List<Category>>(
            future: _cats,
            builder: (context, snap) {
              if (snap.hasError) {
                return LoadError(message: s.loadFailed, onRetry: () => setState(() => _cats = context.services.content?.categories()));
              }
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final cats = snap.data!;
              return RefreshIndicator(
                onRefresh: () async => setState(() => _cats = context.services.content?.categories()),
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: cats.length,
                  separatorBuilder: (_, _) => const Divider(height: 1, indent: 72),
                  itemBuilder: (context, i) {
                    final c = cats[i];
                    return ListTile(
                      leading: CircleAvatar(
                        backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                        child: Icon(categoryIcon(c.icon), color: Theme.of(context).colorScheme.onPrimaryContainer),
                      ),
                      title: Text(c.name(context.lang)),
                      subtitle: Text(c.name(context.lang.other)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(SectionRoute(context, builder: (_) => ChapterListScreen(category: c))),
                    );
                  },
                ),
              );
            },
          );
  }
}
