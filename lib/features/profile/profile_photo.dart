import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/error/app_exception.dart';
import '../../core/providers/session_providers.dart';
import '../transactions/data/receipt_repository.dart';
import 'photo_cropper.dart';
import 'photo_viewer.dart';
import '../transactions/presentation/providers/transaction_providers.dart';

const _photoId = 'profile_photo';

class ProfilePhotoNotifier extends AsyncNotifier<Uint8List?> {
  @override
  Future<Uint8List?> build() async {
    final uid = ref.watch(uidProvider);
    if (uid == null) return null;
    try {
      return await ref.read(receiptRepositoryProvider).fetch(uid, _photoId);
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> choose(ImageSource source) async {
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 90,
        preferredCameraDevice: CameraDevice.front,
      );
      return file == null ? null : await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  Future<String?> save(Uint8List bytes) async {
    final uid = ref.read(uidProvider);
    if (uid == null) return 'Sesi berakhir. Masuk lagi.';
    try {
      ReceiptRepository.ensureSize(bytes);
      await ref.read(receiptRepositoryProvider).save(uid, _photoId, bytes);
      state = AsyncData(bytes);
      return null;
    } on AppException catch (e) {
      return e.message;
    } catch (_) {
      return 'Gagal menyimpan foto. Periksa koneksi internet.';
    }
  }

  Future<String?> remove() async {
    final uid = ref.read(uidProvider);
    if (uid == null) return null;
    try {
      await ref.read(receiptRepositoryProvider).delete(uid, _photoId);
      state = const AsyncData(null);
      return null;
    } on AppException catch (e) {
      return e.message;
    } catch (_) {
      return 'Gagal menghapus foto.';
    }
  }
}

final profilePhotoProvider =
    AsyncNotifierProvider<ProfilePhotoNotifier, Uint8List?>(
      ProfilePhotoNotifier.new,
    );

class ProfileAvatar extends ConsumerWidget {
  const ProfileAvatar({
    super.key,
    required this.radius,
    required this.name,
    this.background,
    this.foreground,
    this.onTap,
    this.onBadgeTap,
    this.heroTag,
    this.badge = false,
  });

  final double radius;
  final String? name;
  final Color? background;
  final Color? foreground;
  final VoidCallback? onTap;
  final VoidCallback? onBadgeTap;
  final String? heroTag;
  final bool badge;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    final photo = ref.watch(profilePhotoProvider).valueOrNull;
    final initial = (name == null || name!.trim().isEmpty)
        ? null
        : name!.trim().characters.first.toUpperCase();
    final fg = foreground ?? cs.onPrimaryContainer;

    final avatar = CircleAvatar(
      radius: radius,
      backgroundColor: background ?? cs.primaryContainer,
      backgroundImage: photo == null ? null : MemoryImage(photo),
      child: photo != null
          ? null
          : initial == null
          ? Icon(Icons.person_rounded, size: radius, color: fg)
          : Text(
              initial,
              style: TextStyle(
                fontSize: radius * 0.9,
                fontWeight: FontWeight.w800,
                color: fg,
              ),
            ),
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        GestureDetector(
          onTap: onTap,
          child: heroTag == null ? avatar : Hero(tag: heroTag!, child: avatar),
        ),
        if (badge)
          Positioned(
            right: -2,
            bottom: -2,
            child: GestureDetector(
              onTap: onBadgeTap ?? onTap,
              child: Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: cs.primary,
                  shape: BoxShape.circle,
                  border: Border.all(color: cs.surface, width: 2),
                ),
                child: Icon(
                  Icons.photo_camera_rounded,
                  size: radius * 0.4,
                  color: cs.onPrimary,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

Future<void> showProfilePhotoSheet(BuildContext context, WidgetRef ref) async {
  final current = ref.read(profilePhotoProvider).valueOrNull;
  final action = await showModalBottomSheet<int>(
    context: context,
    useRootNavigator: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_rounded),
            title: const Text('Ambil foto'),
            onTap: () => Navigator.pop(context, 0),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_rounded),
            title: const Text('Pilih dari galeri'),
            onTap: () => Navigator.pop(context, 1),
          ),
          if (current != null) ...[
            ListTile(
              leading: const Icon(Icons.crop_rounded),
              title: const Text('Potong ulang foto ini'),
              onTap: () => Navigator.pop(context, 3),
            ),
            ListTile(
              leading: Icon(
                Icons.delete_outline_rounded,
                color: Theme.of(context).colorScheme.error,
              ),
              title: const Text('Hapus foto'),
              onTap: () => Navigator.pop(context, 2),
            ),
          ],
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (action == null || !context.mounted) return;
  final notifier = ref.read(profilePhotoProvider.notifier);
  String? error;
  if (action == 2) {
    error = await notifier.remove();
  } else {
    final raw = action == 3
        ? current
        : await notifier.choose(
            action == 0 ? ImageSource.camera : ImageSource.gallery,
          );
    if (raw == null || !context.mounted) return;
    final cropped = await showPhotoCropper(context, raw);
    if (cropped == null) return;
    error = await notifier.save(cropped);
  }
  if (error != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
  }
}

Future<void> openProfilePhoto(BuildContext context, WidgetRef ref) async {
  final photo = ref.read(profilePhotoProvider).valueOrNull;
  if (photo == null) {
    await showProfilePhotoSheet(context, ref);
    return;
  }
  await showProfilePhotoViewer(
    context,
    photo: photo,
    heroTag: 'profile_photo_hero',
    onChange: () => showProfilePhotoSheet(context, ref),
  );
}
