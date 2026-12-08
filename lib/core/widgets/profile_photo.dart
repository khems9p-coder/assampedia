import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../app_scope.dart';

/// The student's round profile photo, or their initials when there is none.
/// With [editable], a small camera badge lets them add, change or remove it.
class ProfilePhoto extends StatefulWidget {
  const ProfilePhoto({super.key, this.radius = 40, this.editable = false});
  final double radius;
  final bool editable;

  @override
  State<ProfilePhoto> createState() => _ProfilePhotoState();
}

class _ProfilePhotoState extends State<ProfilePhoto> {
  bool _busy = false;

  Future<void> _change() async {
    final s = context.s;
    final auth = context.services.auth;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(leading: const Icon(Icons.photo_camera_outlined), title: Text(s.takePhoto), onTap: () => Navigator.pop(c, 'camera')),
            ListTile(leading: const Icon(Icons.photo_library_outlined), title: Text(s.chooseFromGallery), onTap: () => Navigator.pop(c, 'gallery')),
            if (auth.photoUrl != null)
              ListTile(leading: const Icon(Icons.delete_outline), title: Text(s.removePhoto), onTap: () => Navigator.pop(c, 'remove')),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (choice == 'remove') {
        setState(() => _busy = true);
        await auth.removePhoto();
      } else {
        // Small and square-ish so it uploads fast on mobile data.
        final file = await ImagePicker().pickImage(
          source: choice == 'camera' ? ImageSource.camera : ImageSource.gallery,
          maxWidth: 512,
          maxHeight: 512,
          imageQuality: 80,
          preferredCameraDevice: CameraDevice.front,
        );
        if (file == null || !mounted) return;
        setState(() => _busy = true);
        await auth.setPhoto(await file.readAsBytes());
        messenger.showSnackBar(SnackBar(content: Text(s.photoSaved)));
      }
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(s.photoFailed)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auth = context.services.auth;
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) {
        final url = auth.photoUrl;
        final name = (auth.profile?.fullName ?? '').trim();
        final initials = name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).map((w) => w.characters.first.toUpperCase()).join();
        final r = widget.radius;
        final circle = CircleAvatar(
          radius: r,
          backgroundColor: theme.colorScheme.surfaceContainerHigh,
          foregroundColor: theme.colorScheme.onSurface,
          foregroundImage: url == null ? null : NetworkImage(url),
          child: _busy
              ? SizedBox(width: r * 0.6, height: r * 0.6, child: const CircularProgressIndicator(strokeWidth: 2.5))
              : initials.isEmpty
              ? Icon(Icons.person_outline, size: r)
              : Text(initials, style: TextStyle(fontSize: r * 0.6, fontWeight: FontWeight.w600)),
        );
        if (!widget.editable || !auth.isSignedIn) return circle;
        return Semantics(
          button: true,
          label: url == null ? context.s.addPhoto : context.s.changePhoto,
          child: GestureDetector(
            onTap: _busy ? null : _change,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                circle,
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    padding: EdgeInsets.all(r * 0.12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary,
                      shape: BoxShape.circle,
                      border: Border.all(color: theme.colorScheme.surface, width: 2),
                    ),
                    child: Icon(Icons.photo_camera, size: r * 0.36, color: theme.colorScheme.onPrimary),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
