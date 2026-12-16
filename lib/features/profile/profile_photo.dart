import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/error/app_exception.dart';
import '../../core/providers/session_providers.dart';
import '../transactions/data/receipt_repository.dart';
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

  Future<String?> pick(ImageSource source) async {
    final uid = ref.read(uidProvider);
    if (uid == null) return 'Sesi berakhir. Masuk lagi.';
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 80,
        preferredCameraDevice: CameraDevice.front,
      );
      if (file == null) return null;
      final bytes = await file.readAsBytes();
      ReceiptRepository.ensureSize(bytes);
      await ref.read(receiptRepositoryProvider).save(uid, _photoId, bytes);
      state = AsyncData(bytes);
      return null;
    } on AppException catch (e) {
      return e.message;
    } catch (_) {
      return 'Gagal memuat foto. Periksa izin kamera atau galeri.';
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
    this.badge = false,
  });

  final double radius;
  final String? name;
  final Color? background;
  final Color? foreground;
  final VoidCallback? onTap;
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

    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          avatar,
          if (badge)
            Positioned(
              right: -2,
              bottom: -2,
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
        ],
      ),
    );
  }
}

Future<void> showProfilePhotoSheet(BuildContext context, WidgetRef ref) async {
  final hasPhoto = ref.read(profilePhotoProvider).valueOrNull != null;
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
          if (hasPhoto)
            ListTile(
              leading: Icon(
                Icons.delete_outline_rounded,
                color: Theme.of(context).colorScheme.error,
              ),
              title: const Text('Hapus foto'),
              onTap: () => Navigator.pop(context, 2),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
  if (action == null || !context.mounted) return;
  final notifier = ref.read(profilePhotoProvider.notifier);
  final error = switch (action) {
    0 => await notifier.pick(ImageSource.camera),
    1 => await notifier.pick(ImageSource.gallery),
    _ => await notifier.remove(),
  };
  if (error != null && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error)));
  }
}
