import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../../../widgets/net_image.dart';
import '../portal_kit.dart';
import 'content_kit.dart';

/// An image chosen on the device, ready to send as a multipart field.
class PickedImage {
  PickedImage(this.name, this.bytes);
  final String name;
  final Uint8List bytes;

  MultipartFile toMultipart() => MultipartFile.fromBytes(bytes, filename: name);
}

/// Shrinks a picked image so the longest side is at most [max] px and re-encodes it as JPEG,
/// so covers stay small and never hit the server's upload size limit. Decoding and resizing
/// use the engine's native codec; only the small result is encoded in Dart.
/// Returns null when the image cannot be decoded or is already small enough.
Future<Uint8List?> shrinkImage(Uint8List bytes, {int max = 1280}) async {
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    final desc = await ui.ImageDescriptor.encoded(buffer);
    final w = desc.width, h = desc.height;
    final longest = w > h ? w : h;
    if (longest <= max && bytes.length < 600 * 1024) {
      desc.dispose();
      buffer.dispose();
      return null;
    }
    final scale = longest > max ? max / longest : 1.0;
    final tw = (w * scale).round(), th = (h * scale).round();
    final codec = await desc.instantiateCodec(targetWidth: tw, targetHeight: th);
    final frame = await codec.getNextFrame();
    final rgba = await frame.image.toByteData(format: ui.ImageByteFormat.rawRgba);
    frame.image.dispose();
    codec.dispose();
    desc.dispose();
    buffer.dispose();
    if (rgba == null) return null;
    final out = img.Image.fromBytes(
      width: tw,
      height: th,
      bytes: rgba.buffer,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    );
    return Uint8List.fromList(img.encodeJpg(out, quality: 85));
  } catch (_) {
    return null;
  }
}

/// Opens the system picker for one image. Returns null when cancelled or too big.
Future<PickedImage?> pickImage(
  BuildContext context, {
  int maxBytes = 8 * 1024 * 1024,
}) async {
  try {
    final files = await FilePicker.pickFiles(type: FileType.image);
    if (files.isEmpty) return null;
    final f = files.first;
    final size = f.lengthSync() ?? await f.length() ?? 0;
    if (size > maxBytes) {
      if (context.mounted) {
        portalToast(
          context,
          tr(
            context,
            'Image is too large (max ${formatBytes(maxBytes)}).',
            'Picha ni kubwa mno (kiwango ${formatBytes(maxBytes)}).',
          ),
        );
      }
      return null;
    }
    final bytes = await f.readAsBytes();
    final small = await shrinkImage(bytes);
    if (small == null) return PickedImage(f.name, bytes);
    final base = f.name.contains('.') ? f.name.substring(0, f.name.lastIndexOf('.')) : f.name;
    return PickedImage('$base.jpg', small);
  } catch (e) {
    if (context.mounted) portalError(context, e);
    return null;
  }
}

/// Image preview box with "choose" / "remove" actions: shows the picked file,
/// else the current [url].
class ImagePickBox extends StatelessWidget {
  const ImagePickBox({
    super.key,
    required this.label,
    required this.url,
    required this.picked,
    required this.onPicked,
    required this.onCleared,
    this.aspectRatio = 9 / 16,
    this.width = 120,
    this.error,
  });

  final String label;
  final String url;
  final PickedImage? picked;
  final ValueChanged<PickedImage> onPicked;
  final VoidCallback onCleared;
  final double aspectRatio;
  final double width;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final has = picked != null || url.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FieldLabel(label),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            GestureDetector(
              onTap: () async {
                final p = await pickImage(context);
                if (p != null) onPicked(p);
              },
              child: Container(
                width: width,
                decoration: BoxDecoration(
                  color: AppColors.surface2,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: error != null ? AppColors.danger : AppColors.border,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: AspectRatio(
                  aspectRatio: aspectRatio,
                  child: picked != null
                      ? Image.memory(picked!.bytes, fit: BoxFit.cover)
                      : url.isNotEmpty
                      ? NetImage(url, memCacheWidth: 400)
                      : Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.add_photo_alternate_outlined,
                              color: AppColors.textDim,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              tr(context, 'Choose', 'Chagua'),
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textDim,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextButton.icon(
                    onPressed: () async {
                      final p = await pickImage(context);
                      if (p != null) onPicked(p);
                    },
                    icon: const Icon(Icons.upload_rounded, size: 18),
                    label: Text(
                      has
                          ? tr(context, 'Change image', 'Badilisha picha')
                          : tr(context, 'Upload image', 'Pakia picha'),
                    ),
                  ),
                  if (has)
                    TextButton.icon(
                      onPressed: onCleared,
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: AppColors.textMuted,
                      ),
                      label: Text(
                        tr(context, 'Remove', 'Ondoa'),
                        style: TextStyle(color: AppColors.textMuted),
                      ),
                    ),
                  if (picked != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 12),
                      child: Text(
                        '${picked!.name} · ${formatBytes(picked!.bytes.length)}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: AppColors.textDim,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        if (error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              error!,
              style: const TextStyle(color: AppColors.danger, fontSize: 12),
            ),
          ),
      ],
    );
  }
}
