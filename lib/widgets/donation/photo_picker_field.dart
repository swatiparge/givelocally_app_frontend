import 'dart:io';
import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';

/// Consistent photo-picker UI used across all donation forms.
///
/// Shows an inline horizontal strip:
///   [+ Add Photo] [img1 ×] [img2 ×] …
/// with a label, counter, and optional hint below.
class DonationPhotoPicker extends StatelessWidget {
  const DonationPhotoPicker({
    super.key,
    required this.images,
    required this.onAdd,
    required this.onRemove,
    this.existingImageUrls = const [],
    this.onRemoveExisting,
    this.maxImages = 5,
    this.label = 'Photos',
    this.hint,
  });

  final List<File> images;
  final List<String> existingImageUrls;
  final VoidCallback onAdd;
  final void Function(int index) onRemove;
  final void Function(int index)? onRemoveExisting;
  final int maxImages;
  final String label;
  final String? hint;

  int get _total => images.length + existingImageUrls.length;
  bool get _canAdd => _total < maxImages;

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFF43A047);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // ── header ─────────────────────────────────────────────────────────
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 14,
                color: Color(0xFF1A1A1A),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: _total >= maxImages
                    ? accent.withOpacity(0.12)
                    : Colors.grey.shade100,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                '$_total / $maxImages',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: _total >= maxImages ? accent : Colors.grey.shade600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // ── photo strip ────────────────────────────────────────────────────
        SizedBox(
          height: 90,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _canAdd
                ? existingImageUrls.length + images.length + 1
                : existingImageUrls.length + images.length,
            separatorBuilder: (_, __) => const SizedBox(width: 10),
            itemBuilder: (context, index) {
              // "Add" button – always first when there's space
              if (_canAdd && index == 0) {
                return _AddTile(onTap: onAdd, accent: accent);
              }
              final dataIndex = _canAdd ? index - 1 : index;

              // Existing (network) images
              if (dataIndex < existingImageUrls.length) {
                return _PhotoTile.network(
                  url: existingImageUrls[dataIndex],
                  onRemove: onRemoveExisting != null
                      ? () => onRemoveExisting!(dataIndex)
                      : null,
                );
              }

              // New (local) images
              final localIndex = dataIndex - existingImageUrls.length;
              return _PhotoTile.file(
                file: images[localIndex],
                onRemove: () => onRemove(localIndex),
              );
            },
          ),
        ),

        // ── hint ───────────────────────────────────────────────────────────
        if (hint != null) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.info_outline, size: 13, color: Colors.grey.shade500),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  hint!,
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

// ─── "Add Photo" tile ────────────────────────────────────────────────────────

class _AddTile extends StatelessWidget {
  const _AddTile({required this.onTap, required this.accent});
  final VoidCallback onTap;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 90,
        height: 90,
        decoration: BoxDecoration(
          color: accent.withOpacity(0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: accent.withOpacity(0.35),
            width: 1.5,
            strokeAlign: BorderSide.strokeAlignInside,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_a_photo_outlined, color: accent, size: 26),
            const SizedBox(height: 5),
            Text(
              'Add Photo',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Individual photo tile ────────────────────────────────────────────────────

class _PhotoTile extends StatelessWidget {
  const _PhotoTile({required this.child, required this.onRemove});

  final Widget child;
  final VoidCallback? onRemove;

  factory _PhotoTile.file({required File file, required VoidCallback onRemove}) {
    return _PhotoTile(
      onRemove: onRemove,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.file(file, width: 90, height: 90, fit: BoxFit.cover),
      ),
    );
  }

  factory _PhotoTile.network({
    required String url,
    required VoidCallback? onRemove,
  }) {
    return _PhotoTile(
      onRemove: onRemove,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: CachedNetworkImage(
          imageUrl: url,
          width: 90,
          height: 90,
          fit: BoxFit.cover,
          placeholder: (_, __) => Container(
            width: 90,
            height: 90,
            color: Colors.grey.shade200,
            child: const Center(
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          ),
          errorWidget: (_, __, ___) => Container(
            width: 90,
            height: 90,
            color: Colors.grey.shade300,
            child: const Icon(Icons.image_not_supported, color: Colors.grey),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 90,
      height: 90,
      child: Stack(
        children: [
          child,
          if (onRemove != null)
            Positioned(
              right: 4,
              top: 4,
              child: GestureDetector(
                onTap: onRemove,
                child: Container(
                  width: 22,
                  height: 22,
                  decoration: const BoxDecoration(
                    color: Colors.black54,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.close, color: Colors.white, size: 13),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
