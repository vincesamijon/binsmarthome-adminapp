import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'bouncy_card.dart';

class BannerManager extends StatefulWidget {
  const BannerManager({super.key, required this.client});

  final SupabaseClient client;

  @override
  State<BannerManager> createState() => _BannerManagerState();
}

class _BannerManagerState extends State<BannerManager> {
  static const _bucket = 'promotional-banners';
  static const _table = 'promotional_banners';
  static const _targetRatio = 45 / 11;

  late Future<List<Map<String, dynamic>>> _banners;
  bool _uploading = false;
  final Set<String> _deleting = {};

  @override
  void initState() {
    super.initState();
    _banners = _loadBanners();
  }

  Future<List<Map<String, dynamic>>> _loadBanners() async {
    final rows = await widget.client
        .from(_table)
        .select('id, title, image_path, created_at')
        .order('created_at', ascending: false);
    return rows;
  }

  void _refresh() {
    final banners = _loadBanners();
    setState(() {
      _banners = banners;
    });
  }

  Future<void> _addBanner() async {
    if (_uploading) return;
    final draft = await showDialog<_BannerDraft>(
      context: context,
      builder: (context) => const _BannerComposerDialog(),
    );
    if (draft == null || !mounted) return;

    setState(() {
      _uploading = true;
    });
    String? uploadedPath;
    try {
      final file = draft.image;
      final bytes = await file.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final width = frame.image.width;
      final height = frame.image.height;
      frame.image.dispose();
      codec.dispose();

      final ratio = width / height;
      if ((ratio - _targetRatio).abs() / _targetRatio > .01) {
        throw const FormatException(
          'Choose an image with a 45:11 aspect ratio.',
        );
      }

      final extension = file.name.split('.').last.toLowerCase();
      final contentType = switch (extension) {
        'png' => 'image/png',
        'webp' => 'image/webp',
        'jpg' || 'jpeg' => 'image/jpeg',
        _ => throw const FormatException('Choose a PNG, JPG, or WebP image.'),
      };
      uploadedPath = '${DateTime.now().microsecondsSinceEpoch}.$extension';

      await widget.client.storage
          .from(_bucket)
          .uploadBinary(
            uploadedPath,
            bytes,
            fileOptions: FileOptions(contentType: contentType),
          );
      await widget.client.from(_table).insert({
        'title': draft.title,
        'image_path': uploadedPath,
      });

      if (!mounted) return;
      _refresh();
      _showMessage('Banner added.');
    } catch (error) {
      var message = error.toString();
      if (uploadedPath != null) {
        try {
          await widget.client.storage.from(_bucket).remove([uploadedPath]);
        } catch (cleanupError) {
          message = '$message (Image cleanup failed: $cleanupError)';
        }
      }
      if (mounted) _showMessage('Unable to add banner: $message');
    } finally {
      if (mounted) {
        setState(() {
          _uploading = false;
        });
      }
    }
  }

  Future<bool> _removeBanner(Map<String, dynamic> banner) async {
    final id = banner['id'].toString();
    final path = banner['image_path'].toString();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove banner?'),
        content: const Text(
          'This removes the banner from the customer-facing banner list.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return false;

    setState(() {
      _deleting.add(id);
    });
    try {
      await widget.client.from(_table).delete().eq('id', id);
      if (mounted) _refresh();
      try {
        await widget.client.storage.from(_bucket).remove([path]);
        if (mounted) _showMessage('Banner removed.');
      } catch (error) {
        if (mounted) {
          _showMessage(
            'Banner removed, but its stored image could not be deleted: $error',
          );
        }
      }
      return true;
    } catch (error) {
      if (mounted) _showMessage('Unable to remove banner: $error');
      return false;
    } finally {
      if (mounted) {
        setState(() {
          _deleting.remove(id);
        });
      }
    }
  }

  Future<void> _openBannerFolder(
    List<Map<String, dynamic>> savedBanners,
  ) async {
    final banners = List<Map<String, dynamic>>.of(savedBanners);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Row(
            children: [
              const Icon(Icons.folder_rounded),
              const SizedBox(width: 10),
              Expanded(child: Text('Saved banners (${banners.length})')),
            ],
          ),
          content: SizedBox(
            width: 520,
            child: banners.isEmpty
                ? const Text('No banners have been saved yet.')
                : ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 520),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: banners.length,
                      separatorBuilder: (context, index) =>
                          const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final banner = banners[index];
                        final id = banner['id'].toString();
                        final createdAt = DateTime.tryParse(
                          banner['created_at']?.toString() ?? '',
                        );
                        return ListTile(
                          leading: const Icon(Icons.image_outlined),
                          title: Text(
                            (banner['title'] ?? 'Untitled banner').toString(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          subtitle: createdAt == null
                              ? null
                              : Text(
                                  MaterialLocalizations.of(
                                    context,
                                  ).formatMediumDate(createdAt.toLocal()),
                                ),
                          onTap: () => _showBannerPreview(banner),
                          trailing: IconButton(
                            tooltip: 'Remove banner',
                            onPressed: _deleting.contains(id)
                                ? null
                                : () async {
                                    final removed = await _removeBanner(banner);
                                    if (removed && dialogContext.mounted) {
                                      setDialogState(() {
                                        banners.removeWhere(
                                          (item) => item['id'].toString() == id,
                                        );
                                      });
                                    }
                                  },
                            icon: _deleting.contains(id)
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.delete_outline_rounded),
                          ),
                        );
                      },
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showBannerPreview(Map<String, dynamic> banner) async {
    final imageUrl = widget.client.storage
        .from(_bucket)
        .getPublicUrl(banner['image_path'].toString());
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text((banner['title'] ?? 'Untitled banner').toString()),
        content: SizedBox(width: 640, child: _BannerTile(imageUrl: imageUrl)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return BouncyCard(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Promotional banners',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Add PNG, JPG, or WebP images in a 45:11 ratio.',
                      style: TextStyle(color: colors.onSurfaceVariant),
                    ),
                  ],
                ),
                FilledButton.icon(
                  onPressed: _uploading ? null : _addBanner,
                  icon: _uploading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.add_photo_alternate_outlined),
                  label: Text(_uploading ? 'Uploading…' : 'Add banner'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Divider(height: 1),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _banners,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Unable to load banners: ${snapshot.error}',
                          style: TextStyle(color: colors.error),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Retry',
                        onPressed: _refresh,
                        icon: const Icon(Icons.refresh_rounded),
                      ),
                    ],
                  );
                }
                if (!snapshot.hasData) {
                  return const ListTile(
                    leading: Icon(Icons.folder_outlined),
                    title: Text('Saved banners'),
                    trailing: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  );
                }
                final banners = snapshot.data!;
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.folder_rounded),
                  title: const Text('Saved banners'),
                  subtitle: Text(
                    banners.isEmpty
                        ? 'No banners saved yet'
                        : '${banners.length} ${banners.length == 1 ? 'banner' : 'banners'} stored',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _openBannerFolder(banners),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _BannerTile extends StatelessWidget {
  const _BannerTile({required this.imageUrl});

  final String imageUrl;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: Stack(
      children: [
        AspectRatio(
          aspectRatio: 45 / 11,
          child: Image.network(
            imageUrl,
            width: double.infinity,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) => ColoredBox(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              child: const Center(child: Icon(Icons.broken_image_outlined)),
            ),
          ),
        ),
      ],
    ),
  );
}

class _BannerDraft {
  const _BannerDraft({required this.title, required this.image});

  final String title;
  final XFile image;
}

class _BannerComposerDialog extends StatefulWidget {
  const _BannerComposerDialog();

  @override
  State<_BannerComposerDialog> createState() => _BannerComposerDialogState();
}

class _BannerComposerDialogState extends State<_BannerComposerDialog> {
  final _titleController = TextEditingController();
  XFile? _image;
  bool _pickingImage = false;

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    if (_pickingImage) return;
    setState(() {
      _pickingImage = true;
    });
    try {
      final image = await ImagePicker().pickImage(source: ImageSource.gallery);
      if (image != null && mounted) {
        setState(() {
          _image = image;
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to select image: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _pickingImage = false;
        });
      }
    }
  }

  void _submit() {
    final title = _titleController.text.trim();
    final image = _image;
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a title for the banner.')),
      );
      return;
    }
    if (image == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Choose a banner image.')));
      return;
    }
    Navigator.pop(context, _BannerDraft(title: title, image: image));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Add banner'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _titleController,
            maxLength: 100,
            autofocus: true,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Banner title',
              hintText: 'e.g. Summer appliance sale',
              prefixIcon: Icon(Icons.title_rounded),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _pickingImage ? null : _pickImage,
            icon: _pickingImage
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.image_outlined),
            label: Text(
              _image?.name ?? 'Choose banner image',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Use a PNG, JPG, or WebP image with a 45:11 ratio.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _pickingImage ? null : _submit,
        child: const Text('Upload banner'),
      ),
    ],
  );
}
