import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../i18n/app_lang.dart';
import '../theme/theme_controller.dart';

/// Light / dark / follow phone, and a row of colours to choose from.
/// Used in Me > Appearance and in the side menu's Theme sheet.
class ThemePicker extends StatelessWidget {
  const ThemePicker({super.key});

  /// Opens the picker in a sheet from the bottom of the screen.
  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(0, 0, 0, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(c.s.theme, style: Theme.of(c).textTheme.titleLarge),
            ),
            const ThemePicker(),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = context.s;
    final controller = context.services.theme;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final dark = theme.brightness == Brightness.dark;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SegmentedButton<ThemeMode>(
                segments: [
                  ButtonSegment(value: ThemeMode.system, label: Text(s.followPhone)),
                  ButtonSegment(value: ThemeMode.light, label: Text(s.light)),
                  ButtonSegment(value: ThemeMode.dark, label: Text(s.dark)),
                ],
                showSelectedIcon: false,
                selected: {controller.mode},
                onSelectionChanged: (v) => controller.setMode(v.first),
              ),
              const SizedBox(height: 16),
              Text(s.themeColour, style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final a in AppAccent.values)
                    Expanded(
                      child: Semantics(
                        selected: controller.accent == a,
                        button: true,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => controller.setAccent(a),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Column(
                              children: [
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 200),
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: dark ? a.night : a.day,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: controller.accent == a ? theme.colorScheme.onSurface : theme.colorScheme.outlineVariant,
                                      width: controller.accent == a ? 3 : 1,
                                    ),
                                  ),
                                  child: controller.accent == a
                                      ? Icon(Icons.check, size: 20, color: dark ? Colors.black : Colors.white)
                                      : null,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  context.lang == AppLang.assamese ? a.as : a.en,
                                  textAlign: TextAlign.center,
                                  maxLines: 2,
                                  style: theme.textTheme.labelSmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
