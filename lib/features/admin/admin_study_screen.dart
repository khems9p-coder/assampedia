import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/app_scope.dart';
import '../../core/i18n/app_lang.dart';
import '../../core/theme/section_theme.dart';
import '../../core/widgets/common.dart';
import '../../data/admin_repository.dart';
import '../../data/course_models.dart';
import '../../data/study_models.dart';
import 'admin_courses_screen.dart';

const _border = OutlineInputBorder();
const _maxFileBytes = 50 * 1024 * 1024;
const _icons = ['menu_book', 'picture_as_pdf', 'video', 'newspaper', 'school', 'workspace_premium', 'history', 'map', 'account_balance', 'flag'];

String _name(StudySection s) => s.titleEn ?? s.title(AppLang.english);

/// Admin > Study Material: the top-level Free and Premium sections.
class AdminStudyScreen extends StatefulWidget {
  const AdminStudyScreen({super.key});

  @override
  State<AdminStudyScreen> createState() => _AdminStudyScreenState();
}

class _AdminStudyScreenState extends State<AdminStudyScreen> {
  List<StudySection>? _all;
  Object? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_all == null && _error == null) _load();
  }

  Future<void> _load() async {
    try {
      final all = await context.services.admin!.studySections();
      if (mounted) {
        setState(() {
          _all = all;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _add(StudyTier tier) async {
    final top = childSections(_all!, null);
    final saved = await Navigator.of(context).push<StudySection>(
      SectionRoute(context, builder: (_) => StudySectionEditor(section: StudySection(tier: tier, position: top.length + 1))),
    );
    if (saved != null && mounted) await _load();
  }

  Future<void> _open(StudySection s) async {
    await Navigator.of(context).push(SectionRoute(context, builder: (_) => AdminStudySectionScreen(section: s)));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Admin · Study Material')),
      body: _error != null
          ? LoadError(
              message: '$_error\n\nIf this says the table is missing, run supabase/migrations/0012_study_material.sql first.',
              onRetry: () => setState(() => _error = null),
            )
          : all == null
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.only(bottom: 32),
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(
                      'Free sections are the hook: anyone can open them. In Premium sections the first 3 items are a free preview '
                      'and the rest need Premium. Open a section to add sub-sections, PDFs, pictures, YouTube videos, note pages and quizzes.',
                    ),
                  ),
                  for (final tier in StudyTier.values) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 8, 0),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              tier == StudyTier.free ? 'Free sections' : 'Premium sections',
                              style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
                            ),
                          ),
                          TextButton.icon(onPressed: () => _add(tier), icon: const Icon(Icons.add), label: const Text('Add section')),
                        ],
                      ),
                    ),
                    for (final s in childSections(all, null).where((s) => s.tier == tier))
                      ListTile(
                        leading: Icon(categoryIcon(s.icon)),
                        title: Text(_name(s)),
                        subtitle: Text([?s.titleAs, if (!s.isPublished) 'Hidden (draft)'].join(' · ')),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _open(s),
                      ),
                  ],
                ],
              ),
            ),
    );
  }
}

/// One section in Admin: its sub-sections and items.
class AdminStudySectionScreen extends StatefulWidget {
  const AdminStudySectionScreen({super.key, required this.section, this.course, this.openAddMenu = false});
  final StudySection section;

  /// Opens the "Add" menu straight away (from Admin > Quick upload).
  final bool openAddMenu;

  /// Set when this is a course's own content (Admin > Courses).
  final Course? course;

  @override
  State<AdminStudySectionScreen> createState() => _AdminStudySectionScreenState();
}

class _AdminStudySectionScreenState extends State<AdminStudySectionScreen> {
  late StudySection _section = widget.section;
  late Course? _course = widget.course;
  List<StudySection>? _all;
  List<StudyItem>? _items;
  Object? _error;
  bool _busy = false;

  AdminRepository get _admin => context.services.admin!;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_items == null && _error == null) _load();
  }

  Future<void> _load() async {
    try {
      final all = await _admin.studySections();
      final items = await _admin.studyItems(_section.id!);
      if (mounted) {
        final first = _items == null;
        setState(() {
          _all = all;
          _items = items;
          _error = null;
        });
        if (first && widget.openAddMenu) _addMenu();
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _say(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _run(Future<void> Function() job, {String? done}) async {
    setState(() => _busy = true);
    try {
      await job();
      await _load();
      if (done != null) _say(done);
    } catch (e) {
      _say('Could not save: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  int get _nextPosition {
    final items = _items ?? const [];
    return items.isEmpty ? 10 : items.map((i) => i.position).reduce((a, b) => a > b ? a : b) + 10;
  }

  /// Asks for the name (both languages) of a new PDF, picture or video.
  Future<(String?, String?, String?)?> _askNames({required String what, String? suggested, bool askLink = false}) async {
    final en = TextEditingController(text: suggested);
    final as = TextEditingController();
    final link = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('New $what'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (askLink) ...[
                TextField(
                  controller: link,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(labelText: 'YouTube link', hintText: 'https://youtu.be/...', border: _border),
                ),
                const SizedBox(height: 12),
              ],
              TextField(controller: en, decoration: const InputDecoration(labelText: 'Name (English)', border: _border)),
              const SizedBox(height: 12),
              TextField(controller: as, decoration: const InputDecoration(labelText: 'Name (Assamese)', border: _border)),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Add')),
        ],
      ),
    );
    String? v(TextEditingController t) => t.text.trim().isEmpty ? null : t.text.trim();
    final result = (v(en), v(as), v(link));
    for (final t in [en, as, link]) {
      t.dispose();
    }
    if (ok != true) return null;
    if (result.$1 == null && result.$2 == null) {
      _say('Write a name in at least one language.');
      return null;
    }
    return result;
  }

  /// Turns "apsc_history-notes.pdf" into "apsc history notes".
  static String _niceName(String file) =>
      file.replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '').replaceAll(RegExp(r'[_\-]+'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim();

  /// Upload one or many PDFs at once. With several, each is named after its file
  /// (rename any of them later from its ⋮ menu).
  Future<void> _addPdf() async {
    final files = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['pdf']);
    if (files.isEmpty || !mounted) return;
    final ok = <(PlatformFile, int)>[];
    final tooBig = <String>[];
    for (final f in files) {
      final size = await f.length() ?? 0;
      size > _maxFileBytes ? tooBig.add(f.name) : ok.add((f, size));
    }
    if (tooBig.isNotEmpty) _say('Skipped (over 50 MB): ${tooBig.join(', ')}');
    if (ok.isEmpty) return;
    (String?, String?, String?)? names;
    if (ok.length == 1) {
      names = await _askNames(what: 'PDF', suggested: _niceName(ok.single.$1.name));
      if (names == null) return;
    }
    await _run(() async {
      var pos = _nextPosition;
      for (var i = 0; i < ok.length; i++) {
        final (f, size) = ok[i];
        if (ok.length > 1) _say('Uploading ${i + 1} of ${ok.length}: ${f.name}');
        final path = await _admin.uploadStudyFile(await f.xFile.readAsBytes(), f.name);
        await _admin.saveStudyItem(
          StudyItem(
            sectionId: _section.id!,
            position: pos,
            type: StudyItemType.pdf,
            titleEn: names?.$1 ?? _niceName(f.name),
            titleAs: names?.$2,
            filePath: path,
            fileSize: size,
          ),
        );
        pos += 10;
      }
    }, done: ok.length == 1 ? 'PDF added.' : '${ok.length} PDFs added. Tap ⋮ on any of them to rename.');
  }

  /// Upload one or many pictures. With several, they share one name plus a number.
  Future<void> _addPicture() async {
    final files = await ImagePicker().pickMultiImage(maxWidth: 2000, maxHeight: 2000, imageQuality: 85);
    if (files.isEmpty || !mounted) return;
    final names = await _askNames(what: files.length == 1 ? 'picture' : '${files.length} pictures (they get 1, 2, 3… after the name)');
    if (names == null) return;
    String? numbered(String? base, int i) => base == null || files.length == 1 ? base : '$base ${i + 1}';
    await _run(() async {
      var pos = _nextPosition;
      for (var i = 0; i < files.length; i++) {
        if (files.length > 1) _say('Uploading ${i + 1} of ${files.length}');
        final bytes = await files[i].readAsBytes();
        final path = await _admin.uploadStudyFile(bytes, files[i].name);
        await _admin.saveStudyItem(
          StudyItem(
            sectionId: _section.id!,
            position: pos,
            type: StudyItemType.image,
            titleEn: numbered(names.$1, i),
            titleAs: numbered(names.$2, i),
            filePath: path,
            fileSize: bytes.length,
          ),
        );
        pos += 10;
      }
    }, done: files.length == 1 ? 'Picture added.' : '${files.length} pictures added.');
  }

  Future<void> _addVideo() async {
    final names = await _askNames(what: 'video', askLink: true);
    if (names == null) return;
    final link = names.$3;
    if (link == null || Uri.tryParse(link)?.hasScheme != true) return _say('Paste the full video link, starting with https://');
    if (youTubeId(link) == null) _say('Saved. This does not look like a YouTube link, so check that it opens.');
    await _run(
      () => _admin.saveStudyItem(
        StudyItem(sectionId: _section.id!, position: _nextPosition, type: StudyItemType.video, titleEn: names.$1, titleAs: names.$2, videoUrl: link),
      ),
      done: 'Video added.',
    );
  }

  Future<void> _addPage() async {
    final id = await Navigator.of(context).push<String>(SectionRoute(context, builder: (_) => const PagePicker()));
    if (id != null) {
      await _run(() => _admin.saveStudyItem(StudyItem(sectionId: _section.id!, position: _nextPosition, type: StudyItemType.page, contentId: id)));
    }
  }

  Future<void> _addQuiz() async {
    final id = await Navigator.of(context).push<String>(SectionRoute(context, builder: (_) => const QuizPicker()));
    if (id != null) {
      await _run(() => _admin.saveStudyItem(StudyItem(sectionId: _section.id!, position: _nextPosition, type: StudyItemType.quiz, setId: id)));
    }
  }

  Future<void> _addSubSection() async {
    final subs = childSections(_all ?? const [], _section.id);
    final saved = await Navigator.of(context).push<StudySection>(
      SectionRoute(
        context,
        builder: (_) => StudySectionEditor(
          section: StudySection(parentId: _section.id, tier: _section.tier, position: subs.length + 1, isPublished: true),
        ),
      ),
    );
    if (saved != null && mounted) await _load();
  }

  Future<void> _edit() async {
    if (_course != null) {
      final c = await Navigator.of(context).push<Course>(SectionRoute(context, builder: (_) => CourseEditorScreen(course: _course!)));
      if (c != null && mounted) setState(() => _course = c);
      return;
    }
    final saved = await Navigator.of(context).push<StudySection>(SectionRoute(context, builder: (_) => StudySectionEditor(section: _section)));
    if (saved != null && mounted) setState(() => _section = saved);
  }

  Future<void> _delete() async {
    if (_course != null) return _deleteCourse();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this section?'),
        content: const Text('Its sub-sections, items and uploaded files are deleted too. Note pages and quizzes stay in the app.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _admin.deleteStudySection(_section.id!, _all ?? const []);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      _say('Could not delete: $e');
    }
  }

  Future<void> _deleteCourse() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this course?'),
        content: const Text('The course, its sections, subjects, topics and uploaded files are deleted. Chapters and quizzes from the app stay.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _admin.deleteStudySection(_section.id!, _all ?? const []);
      await _admin.deleteCourse(_course!.id!);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      _say('Could not delete: $e');
    }
  }

  Future<void> _itemMenu(StudyItem it) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Rename'), onTap: () => Navigator.pop(c, 'rename')),
            ListTile(
              leading: Icon(it.isPublished ? Icons.visibility_off_outlined : Icons.visibility_outlined),
              title: Text(it.isPublished ? 'Hide (make draft)' : 'Publish'),
              onTap: () => Navigator.pop(c, 'publish'),
            ),
            ListTile(leading: const Icon(Icons.delete_outline), title: const Text('Delete'), onTap: () => Navigator.pop(c, 'delete')),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case 'rename':
        final names = await _askNames(what: 'name', suggested: it.titleEn);
        if (names != null) await _run(() => _admin.renameStudyItem(it.id!, titleEn: names.$1, titleAs: names.$2));
      case 'publish':
        await _run(() => _admin.setStudyItemFlags(it.id!, published: !it.isPublished));
      case 'delete':
        await _run(() => _admin.deleteStudyItem(it), done: 'Deleted.');
    }
  }

  void _reorder(int from, int to) {
    final items = [..._items!];
    items.insert(to, items.removeAt(from));
    setState(() => _items = items);
    _run(() => _admin.reorderStudyItems(items));
  }

  void _addMenu() => showModalBottomSheet<void>(
    context: context,
    builder: (c) {
      Widget opt(IconData icon, String title, String sub, VoidCallback go) => ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(sub),
        onTap: () {
          Navigator.pop(c);
          go();
        },
      );
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              opt(Icons.create_new_folder_outlined, 'Add section / subject / topic', 'A folder inside this one; open it to add more inside', _addSubSection),
              opt(Icons.picture_as_pdf_outlined, 'Upload PDFs', 'Pick one or many from this tablet, up to 50 MB each', _addPdf),
              opt(Icons.image_outlined, 'Upload pictures', 'Pick one or many from the gallery', _addPicture),
              opt(Icons.ondemand_video_outlined, 'Add video', 'Paste a YouTube link', _addVideo),
              opt(Icons.article_outlined, 'Add note page', 'A chapter or exam page already in the app', _addPage),
              opt(Icons.quiz_outlined, 'Add quiz', 'From the Practice Zone', _addQuiz),
            ],
          ),
        ),
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final subs = childSections(_all ?? const [], _section.id);
    final premium = _section.isPremium;
    return Scaffold(
      appBar: AppBar(
        title: Text(_course != null ? (_course!.titleEn ?? _course!.title(AppLang.english)) : _name(_section)),
        actions: [
          IconButton(tooltip: _course != null ? 'Edit course name and description' : 'Edit section', icon: const Icon(Icons.edit_outlined), onPressed: _edit),
          IconButton(tooltip: _course != null ? 'Delete course' : 'Delete section', icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ],
        bottom: _busy ? const PreferredSize(preferredSize: Size.fromHeight(4), child: LinearProgressIndicator()) : null,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy || items == null ? null : _addMenu,
        icon: const Icon(Icons.add),
        label: const Text('Add'),
      ),
      body: _error != null
          ? LoadError(message: '$_error', onRetry: () => setState(() => _error = null))
          : items == null
          ? const Center(child: CircularProgressIndicator())
          : ReorderableListView.builder(
              padding: const EdgeInsets.only(bottom: 96),
              buildDefaultDragHandles: false,
              header: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_course != null)
                    Card(
                      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(
                          'Build this course here: tap Add to make sections, subjects and topics (each can hold more inside), '
                          'and upload PDFs, pictures and YouTube videos straight into any of them. '
                          'The first 3 items of each section or topic are a free preview. '
                          '${_course!.isPublished ? 'The course is published.' : 'The course is hidden (draft): publish it with the edit button.'}',
                        ),
                      ),
                    ),
                  if (_course != null)
                    ListTile(
                      leading: const Icon(Icons.format_list_numbered),
                      title: const Text('Step-by-step lessons from the app'),
                      subtitle: const Text('Chapters and quizzes already in the app, in order, with progress ticks'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(SectionRoute(context, builder: (_) => AdminCourseLessonsScreen(course: _course!))),
                    ),
                  if (_course == null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(
                      '${premium ? 'Premium section: the first 3 items are a free preview; switch "Free" on to give away more.' : 'Free section: everything here is free for everyone.'}'
                      '${_section.isPublished ? '' : ' This section is hidden (draft) until you publish it.'}',
                    ),
                  ),
                  if (subs.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Text(_course != null ? 'Sections, subjects and topics' : 'Sub-sections', style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  for (final s in subs)
                    ListTile(
                      leading: const Icon(Icons.folder_outlined),
                      title: Text(_name(s)),
                      subtitle: Text([s.isPremium ? 'Premium' : 'Free', if (!s.isPublished) 'Hidden (draft)'].join(' · ')),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () async {
                        await Navigator.of(context).push(SectionRoute(context, builder: (_) => AdminStudySectionScreen(section: s)));
                        if (mounted) await _load();
                      },
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Text(
                      items.isEmpty ? 'No items yet. Tap Add.' : 'Items (drag ≡ to change the order, tap for more)',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              itemCount: items.length,
              onReorderItem: _busy ? (_, _) {} : _reorder,
              itemBuilder: (context, i) {
                final it = items[i];
                final preview = premium && i < 3;
                return ListTile(
                  key: ValueKey(it.id),
                  leading: Icon(switch (it.type) {
                    StudyItemType.pdf => Icons.picture_as_pdf_outlined,
                    StudyItemType.image => Icons.image_outlined,
                    StudyItemType.video => Icons.ondemand_video_outlined,
                    StudyItemType.page => Icons.article_outlined,
                    StudyItemType.quiz => Icons.quiz_outlined,
                  }),
                  title: Text(it.title(AppLang.english)),
                  subtitle: Text([
                    it.type.name.toUpperCase(),
                    if (it.fileSize != null) fileSizeLabel(it.fileSize!),
                    if (!premium) 'Free' else if (preview) 'Free preview' else if (it.markedFree) 'Free' else 'Premium',
                    if (!it.isPublished) 'Hidden',
                  ].join(' · ')),
                  onTap: _busy ? null : () => _itemMenu(it),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (premium && !preview)
                        Tooltip(
                          message: 'Free',
                          child: Switch(
                            value: it.markedFree,
                            onChanged: _busy ? null : (v) => _run(() => _admin.setStudyItemFlags(it.id!, free: v)),
                          ),
                        ),
                      ReorderableDragStartListener(index: i, child: const Icon(Icons.drag_handle)),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

/// Name, description, icon, Free/Premium and the published switch of a section.
class StudySectionEditor extends StatefulWidget {
  const StudySectionEditor({super.key, required this.section});
  final StudySection section;

  @override
  State<StudySectionEditor> createState() => _StudySectionEditorState();
}

class _StudySectionEditorState extends State<StudySectionEditor> {
  late final _titleEn = TextEditingController(text: widget.section.titleEn);
  late final _titleAs = TextEditingController(text: widget.section.titleAs);
  late final _descEn = TextEditingController(text: widget.section.descriptionEn);
  late final _descAs = TextEditingController(text: widget.section.descriptionAs);
  late String _icon = widget.section.icon ?? 'menu_book';
  late StudyTier _tier = widget.section.tier;
  late bool _published = widget.section.isPublished;
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_titleEn, _titleAs, _descEn, _descAs]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _v(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Future<void> _save() async {
    if (_v(_titleEn) == null && _v(_titleAs) == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Write a name in at least one language.')));
      return;
    }
    final s = widget.section;
    setState(() => _saving = true);
    try {
      final saved = await context.services.admin!.saveStudySection(
        StudySection(
          id: s.id,
          parentId: s.parentId,
          tier: _tier,
          slug: s.slug,
          titleEn: _v(_titleEn),
          titleAs: _v(_titleAs),
          descriptionEn: _v(_descEn),
          descriptionAs: _v(_descAs),
          icon: _icon,
          position: s.position,
          isPublished: _published,
        ),
      );
      if (mounted) Navigator.of(context).pop(saved);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget field(String label, TextEditingController c, {int lines = 1}) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: c,
        minLines: lines,
        maxLines: lines == 1 ? 1 : 6,
        decoration: InputDecoration(labelText: label, border: _border),
      ),
    );
    final isSub = widget.section.parentId != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.section.id == null ? (isSub ? 'New sub-section' : 'New section') : 'Edit section'),
        actions: [TextButton(onPressed: _saving ? null : _save, child: const Text('Save'))],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          field('Name (English)', _titleEn),
          field('Name (Assamese)', _titleAs),
          field('Short description (English)', _descEn, lines: 2),
          field('Short description (Assamese)', _descAs, lines: 2),
          const Text('Who can open it'),
          const SizedBox(height: 8),
          SegmentedButton<StudyTier>(
            segments: const [
              ButtonSegment(value: StudyTier.free, label: Text('Free'), icon: Icon(Icons.card_giftcard_outlined)),
              ButtonSegment(value: StudyTier.premium, label: Text('Premium'), icon: Icon(Icons.workspace_premium_outlined)),
            ],
            selected: {_tier},
            onSelectionChanged: (v) => setState(() => _tier = v.first),
          ),
          const SizedBox(height: 8),
          Text(
            _tier == StudyTier.free
                ? 'Everything inside is free.'
                : 'The first 3 items are a free preview; the rest need Premium.${isSub ? '' : ' Shows under Study > Premium.'}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          const Text('Icon'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final name in _icons)
                ChoiceChip(label: Icon(categoryIcon(name), size: 20), selected: _icon == name, onSelected: (_) => setState(() => _icon = name)),
            ],
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Published'),
            subtitle: const Text('Students can see it'),
            value: _published,
            onChanged: (v) => setState(() => _published = v),
          ),
        ],
      ),
    );
  }
}

/// Admin > Quick upload: every folder in one list. Tap one to add files to it.
class QuickUploadScreen extends StatefulWidget {
  const QuickUploadScreen({super.key});

  @override
  State<QuickUploadScreen> createState() => _QuickUploadScreenState();
}

class _QuickUploadScreenState extends State<QuickUploadScreen> {
  List<StudySection>? _all;
  Object? _error;
  String _query = '';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_all == null && _error == null) _load();
  }

  Future<void> _load() async {
    try {
      final all = await context.services.admin!.studySections();
      if (mounted) setState(() => _all = all);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  /// "Free › APSC › History" for a folder.
  String _path(StudySection s, Map<String, StudySection> byId) {
    final parts = <String>[_name(s)];
    var p = s.parentId == null ? null : byId[s.parentId];
    while (p != null) {
      parts.insert(0, _name(p));
      p = p.parentId == null ? null : byId[p.parentId];
    }
    return parts.join(' › ');
  }

  /// True for a course's own folders (those are edited from Admin > Courses).
  bool _inCourse(StudySection s, Map<String, StudySection> byId) {
    StudySection? p = s;
    while (p != null) {
      if (p.courseId != null) return true;
      p = p.parentId == null ? null : byId[p.parentId];
    }
    return false;
  }

  Future<void> _newTopSection(StudyTier tier) async {
    final top = childSections(_all!, null);
    final saved = await Navigator.of(context).push<StudySection>(
      SectionRoute(context, builder: (_) => StudySectionEditor(section: StudySection(tier: tier, position: top.length + 1, isPublished: true))),
    );
    if (saved != null && mounted) {
      await _load();
      if (mounted) _open(saved);
    }
  }

  Future<void> _open(StudySection s) async {
    await Navigator.of(context).push(SectionRoute(context, builder: (_) => AdminStudySectionScreen(section: s, openAddMenu: true)));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Quick upload')),
      body: _error != null
          ? LoadError(
              message: '$_error\n\nIf this says the table is missing, run supabase/migrations/0012_study_material.sql first.',
              onRetry: () => setState(() {
                _error = null;
                _load();
              }),
            )
          : all == null
          ? const Center(child: CircularProgressIndicator())
          : Builder(
              builder: (context) {
                final byId = {for (final s in all) s.id!: s};
                final q = _query.trim().toLowerCase();
                final rows = [
                  for (final s in all)
                    if (!_inCourse(s, byId)) (s, _path(s, byId)),
                ]..sort((a, b) => a.$2.toLowerCase().compareTo(b.$2.toLowerCase()));
                final shown = [
                  for (final r in rows)
                    if (q.isEmpty || r.$2.toLowerCase().contains(q) || (r.$1.titleAs ?? '').contains(q)) r,
                ];
                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                  children: [
                    const Text('1. Tap the folder the files belong in.\n2. Choose PDFs, pictures or a YouTube video.\nThat\'s it: they appear in the app straight away.'),
                    const SizedBox(height: 12),
                    TextField(
                      decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Find a folder', border: _border, isDense: true),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                    const SizedBox(height: 8),
                    if (shown.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('No folders yet. Make one below.')),
                    for (final (s, path) in shown)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          leading: Icon(s.parentId == null ? Icons.folder : Icons.folder_open_outlined),
                          title: Text(path),
                          subtitle: Text([s.isPremium ? 'Premium' : 'Free', if (!s.isPublished) 'Hidden (draft)'].join(' · ')),
                          trailing: Icon(Icons.upload_file, color: theme.colorScheme.primary),
                          onTap: () => _open(s),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _newTopSection(StudyTier.free),
                            icon: const Icon(Icons.create_new_folder_outlined),
                            label: const Text('New Free folder'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _newTopSection(StudyTier.premium),
                            icon: const Icon(Icons.create_new_folder_outlined),
                            label: const Text('New Premium folder'),
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              },
            ),
    );
  }
}
