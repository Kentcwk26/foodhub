import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/layout/adaptive_layout.dart';
import '../../core/utils/money.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'staff_helpers.dart';

class MenuManagementScreen extends ConsumerStatefulWidget {
  const MenuManagementScreen({super.key});

  @override
  ConsumerState<MenuManagementScreen> createState() =>
      _MenuManagementScreenState();
}

class _MenuManagementScreenState extends ConsumerState<MenuManagementScreen> {
  final search = TextEditingController();
  String? categoryId;
  bool? availability;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final categoriesAsync = ref.watch(menuCategoriesProvider);
    final itemsAsync = ref.watch(allMenuItemsProvider);
    final categories = categoriesAsync.value ?? const <MenuCategory>[];
    final canSeed =
        categoriesAsync.hasValue &&
        itemsAsync.hasValue &&
        categories.isEmpty &&
        (itemsAsync.value?.isEmpty ?? false);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Menu Management'),
        actions: [
          if (canSeed)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: context.isCompact
                  ? IconButton(
                      tooltip: 'Seed sample menu',
                      onPressed: () => _seed(context),
                      icon: const Icon(Icons.auto_awesome),
                    )
                  : TextButton.icon(
                      onPressed: () => _seed(context),
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('Seed sample menu'),
                    ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: categories.isEmpty
            ? null
            : () => _editItem(context, categories, null),
        icon: const Icon(Icons.add),
        label: const Text('Menu item'),
      ),
      body: AdaptiveScrollPage(
        maxWidth: 1240,
        children: [
          _MenuHeader(
            itemCount: itemsAsync.value?.length,
            categoryCount: categories.length,
            availableCount: itemsAsync.value
                ?.where((item) => item.available)
                .length,
          ),
          const SizedBox(height: 18),
          _CategoryEditor(categories: categories),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Menu Items',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              if (!context.isCompact && itemsAsync.hasValue)
                Text(
                  '${itemsAsync.value!.length} total',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          _Filters(
            search: search,
            categories: categories,
            categoryId: categoryId,
            availability: availability,
            onSearchChanged: (_) => setState(() {}),
            onCategoryChanged: (value) => setState(() => categoryId = value),
            onAvailabilityChanged: (value) =>
                setState(() => availability = value),
          ),
          const SizedBox(height: 16),
          itemsAsync.when(
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => _InlineError(message: '$e'),
            data: (items) {
              final q = search.text.toLowerCase().trim();
              final filtered = items.where((m) {
                return (q.isEmpty ||
                        m.name.toLowerCase().contains(q) ||
                        m.description.toLowerCase().contains(q)) &&
                    (categoryId == null || m.categoryId == categoryId) &&
                    (availability == null || m.available == availability);
              }).toList();

              if (filtered.isEmpty) {
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      children: [
                        Icon(
                          Icons.search_off_outlined,
                          size: 42,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          items.isEmpty
                              ? 'No menu items yet'
                              : 'No menu items match these filters',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          items.isEmpty
                              ? 'Add a category and create your first menu item.'
                              : 'Try changing the search, category or availability filter.',
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                );
              }

              return Column(
                children: [
                  for (final item in filtered)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _MenuItemCard(
                        item: item,
                        categories: categories,
                        onEdit: () => _editItem(context, categories, item),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 88),
        ],
      ),
    );
  }

  Future<void> _seed(BuildContext context) async {
    try {
      await ref.read(menuRepositoryProvider).seedSampleMenuIfEmpty();
    } catch (e) {
      if (context.mounted) await showError(context, e);
    }
  }

  Future<void> _editItem(
    BuildContext context,
    List<MenuCategory> categories,
    MenuItem? item,
  ) async {
    final result = await showDialog<MenuItem>(
      context: context,
      builder: (_) => _MenuItemDialog(item: item, categories: categories),
    );
    if (result == null || !context.mounted) return;
    try {
      await ref.read(menuRepositoryProvider).saveItem(result);
    } catch (e) {
      await showError(context, e);
    }
  }
}

class _MenuHeader extends StatelessWidget {
  const _MenuHeader({
    required this.itemCount,
    required this.categoryCount,
    required this.availableCount,
  });

  final int? itemCount;
  final int categoryCount;
  final int? availableCount;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.all(context.isCompact ? 18 : 22),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Wrap(
        spacing: 20,
        runSpacing: 14,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: context.isCompact ? double.infinity : 430,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Keep your live menu accurate',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Pricing and availability here are shared with staff ordering and the customer QR menu.',
                  style: TextStyle(
                    color: scheme.onPrimaryContainer,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          _HeaderMetric(label: 'Items', value: itemCount?.toString() ?? '—'),
          _HeaderMetric(
            label: 'Available',
            value: availableCount?.toString() ?? '—',
          ),
          _HeaderMetric(label: 'Categories', value: '$categoryCount'),
        ],
      ),
    );
  }
}

class _HeaderMetric extends StatelessWidget {
  const _HeaderMetric({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minWidth: 104),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: Theme.of(context).textTheme.titleLarge),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _Filters extends StatelessWidget {
  const _Filters({
    required this.search,
    required this.categories,
    required this.categoryId,
    required this.availability,
    required this.onSearchChanged,
    required this.onCategoryChanged,
    required this.onAvailabilityChanged,
  });

  final TextEditingController search;
  final List<MenuCategory> categories;
  final String? categoryId;
  final bool? availability;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<String?> onCategoryChanged;
  final ValueChanged<bool?> onAvailabilityChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 720;
        final searchBox = TextField(
          controller: search,
          decoration: const InputDecoration(
            prefixIcon: Icon(Icons.search),
            labelText: 'Search menu',
          ),
          onChanged: onSearchChanged,
        );
        final category = DropdownButtonFormField<String?>(
          initialValue: categoryId,
          decoration: const InputDecoration(labelText: 'Category'),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('All categories'),
            ),
            ...categories.map(
              (c) =>
                  DropdownMenuItem<String?>(value: c.id, child: Text(c.name)),
            ),
          ],
          onChanged: onCategoryChanged,
        );
        final available = DropdownButtonFormField<bool?>(
          initialValue: availability,
          decoration: const InputDecoration(labelText: 'Availability'),
          items: const [
            DropdownMenuItem<bool?>(value: null, child: Text('All')),
            DropdownMenuItem<bool?>(value: true, child: Text('Available')),
            DropdownMenuItem<bool?>(value: false, child: Text('Unavailable')),
          ],
          onChanged: onAvailabilityChanged,
        );

        if (compact) {
          return Column(
            children: [
              searchBox,
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(child: category),
                  const SizedBox(width: 10),
                  Expanded(child: available),
                ],
              ),
            ],
          );
        }
        return Row(
          children: [
            Expanded(flex: 3, child: searchBox),
            const SizedBox(width: 10),
            Expanded(flex: 2, child: category),
            const SizedBox(width: 10),
            Expanded(flex: 2, child: available),
          ],
        );
      },
    );
  }
}

class _CategoryEditor extends ConsumerWidget {
  const _CategoryEditor({required this.categories});
  final List<MenuCategory> categories;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Card(
    child: Padding(
      padding: EdgeInsets.all(context.isCompact ? 16 : 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Categories',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Tap a category to rename it.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              context.isCompact
                  ? IconButton.filledTonal(
                      tooltip: 'Add category',
                      onPressed: () => _add(context, ref),
                      icon: const Icon(Icons.add),
                    )
                  : OutlinedButton.icon(
                      onPressed: () => _add(context, ref),
                      icon: const Icon(Icons.add),
                      label: const Text('Category'),
                    ),
            ],
          ),
          const SizedBox(height: 12),
          if (categories.isEmpty)
            Text(
              'No categories yet.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: categories
                  .map(
                    (c) => InputChip(
                      avatar: const Icon(Icons.label_outline, size: 17),
                      label: Text(c.name),
                      onPressed: () => _rename(context, ref, c),
                      onDeleted: () => _delete(context, ref, c),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    ),
  );

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final name = await askText(
      context,
      title: 'New category',
      label: 'Category name',
    );
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    try {
      await ref
          .read(menuRepositoryProvider)
          .saveCategory(MenuCategory(id: '', name: name.trim()));
    } catch (e) {
      if (context.mounted) await showError(context, e);
    }
  }

  Future<void> _rename(
    BuildContext context,
    WidgetRef ref,
    MenuCategory category,
  ) async {
    final name = await askText(
      context,
      title: 'Rename category',
      label: 'Name',
      initial: category.name,
    );
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    try {
      await ref
          .read(menuRepositoryProvider)
          .saveCategory(MenuCategory(id: category.id, name: name.trim()));
    } catch (e) {
      if (context.mounted) await showError(context, e);
    }
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    MenuCategory category,
  ) async {
    try {
      await ref.read(menuRepositoryProvider).deleteCategory(category.id);
    } catch (e) {
      if (context.mounted) await showError(context, e);
    }
  }
}

class _MenuItemCard extends ConsumerWidget {
  const _MenuItemCard({
    required this.item,
    required this.categories,
    required this.onEdit,
  });

  final MenuItem item;
  final List<MenuCategory> categories;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final category =
        categories
            .where((c) => c.id == item.categoryId)
            .map((c) => c.name)
            .firstOrNull ??
        'Uncategorized';

    final scheme = Theme.of(context).colorScheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 680;

          final media = _MenuMedia(item: item, compact: compact);

          final details = Padding(
            padding: EdgeInsets.all(compact ? 14 : 16),
            child: Column(
              // Important when this card is inside a vertical scroll view:
              // size only to the content rather than attempting to occupy an
              // unbounded height.
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.name,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '$category • '
                            '${formatMoney(item.priceCents)}',
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Switch(
                      value: item.available,
                      onChanged: (value) async {
                        try {
                          await ref
                              .read(menuRepositoryProvider)
                              .setAvailability(item.id, value);
                        } catch (e) {
                          if (context.mounted) {
                            await showError(context, e);
                          }
                        }
                      },
                    ),
                  ],
                ),

                if (item.description.isNotEmpty) ...[
                  const SizedBox(height: 5),
                  Text(
                    item.description,
                    maxLines: compact ? 2 : 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],

                if (item.modifiers.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final modifier in item.modifiers.take(4))
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(modifier.name),
                        ),
                      if (item.modifiers.length > 4)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text('+${item.modifiers.length - 4}'),
                        ),
                    ],
                  ),
                ],

                const SizedBox(height: 10),

                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: item.available
                            ? scheme.primaryContainer
                            : scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        item.available ? 'Available' : 'Unavailable',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                    ),

                    const Spacer(),

                    if (!compact) ...[
                      TextButton.icon(
                        onPressed: onEdit,
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Edit'),
                      ),
                      const SizedBox(width: 4),
                    ],

                    PopupMenuButton<_MenuAction>(
                      tooltip: 'More actions',
                      onSelected: (action) =>
                          _handleAction(context, ref, action),
                      itemBuilder: (context) => [
                        if (compact)
                          const PopupMenuItem(
                            value: _MenuAction.edit,
                            child: ListTile(
                              leading: Icon(Icons.edit_outlined),
                              title: Text('Edit item'),
                            ),
                          ),

                        const PopupMenuItem(
                          value: _MenuAction.image,
                          child: ListTile(
                            leading: Icon(Icons.image_outlined),
                            title: Text('Upload image'),
                          ),
                        ),

                        const PopupMenuItem(
                          value: _MenuAction.video,
                          child: ListTile(
                            leading: Icon(Icons.video_file_outlined),
                            title: Text('Upload video'),
                          ),
                        ),

                        if (item.imageUrl != null)
                          const PopupMenuItem(
                            value: _MenuAction.removeImage,
                            child: ListTile(
                              leading: Icon(Icons.hide_image_outlined),
                              title: Text('Remove image'),
                            ),
                          ),

                        if (item.videoUrl != null)
                          const PopupMenuItem(
                            value: _MenuAction.removeVideo,
                            child: ListTile(
                              leading: Icon(Icons.video_file_outlined),
                              title: Text('Remove video'),
                            ),
                          ),

                        const PopupMenuDivider(),

                        const PopupMenuItem(
                          value: _MenuAction.delete,
                          child: ListTile(
                            leading: Icon(Icons.delete_outline),
                            title: Text('Delete item'),
                          ),
                        ),
                      ],
                      icon: const Icon(Icons.more_horiz),
                    ),
                  ],
                ),
              ],
            ),
          );

          // Mobile / narrow layout.
          if (compact) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [media, details],
            );
          }

          // Desktop layout.
          //
          // Do NOT use CrossAxisAlignment.stretch here because this Card is
          // inside a vertically scrolling parent and therefore receives an
          // unbounded maximum height.
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 168, height: 180, child: media),
              Expanded(child: details),
            ],
          );
        },
      ),
    );
  }

  Future<void> _handleAction(
    BuildContext context,
    WidgetRef ref,
    _MenuAction action,
  ) async {
    switch (action) {
      case _MenuAction.edit:
        onEdit();
        return;

      case _MenuAction.image:
        await _upload(context, ref, image: true);
        return;

      case _MenuAction.video:
        await _upload(context, ref, image: false);
        return;

      case _MenuAction.removeImage:
        try {
          await ref.read(menuRepositoryProvider).removeImage(item);
        } catch (e) {
          if (context.mounted) {
            await showError(context, e);
          }
        }
        return;

      case _MenuAction.removeVideo:
        try {
          await ref.read(menuRepositoryProvider).removeVideo(item);
        } catch (e) {
          if (context.mounted) {
            await showError(context, e);
          }
        }
        return;

      case _MenuAction.delete:
        try {
          await ref.read(menuRepositoryProvider).deleteItem(item);
        } catch (e) {
          if (context.mounted) {
            await showError(context, e);
          }
        }
        return;
    }
  }

  Future<void> _upload(
    BuildContext context,
    WidgetRef ref, {
    required bool image,
  }) async {
    try {
      final file = await FilePicker.pickFile(
        type: image ? FileType.image : FileType.video,
      );

      if (file == null) {
        return;
      }

      final bytes = await file.readAsBytes();

      final ext = _extensionFromName(file.name);

      final mime = image ? _imageMime(ext) : _videoMime(ext);

      final uploaded = await ref
          .read(menuRepositoryProvider)
          .uploadMedia(bytes: bytes, fileName: file.name, contentType: mime);

      await ref
          .read(menuRepositoryProvider)
          .saveItem(
            MenuItem(
              id: item.id,
              name: item.name,
              description: item.description,
              priceCents: item.priceCents,
              categoryId: item.categoryId,
              available: item.available,
              imageUrl: image ? uploaded.url : item.imageUrl,
              imagePath: image ? uploaded.path : item.imagePath,
              videoUrl: image ? item.videoUrl : uploaded.url,
              videoPath: image ? item.videoPath : uploaded.path,
              modifiers: item.modifiers,
            ),
          );
    } catch (e) {
      if (context.mounted) {
        await showError(context, e);
      }
    }
  }

  String _extensionFromName(String fileName) {
    final dotIndex = fileName.lastIndexOf('.');

    if (dotIndex == -1 || dotIndex == fileName.length - 1) {
      return '';
    }

    return fileName.substring(dotIndex + 1).toLowerCase();
  }

  String _imageMime(String ext) {
    return switch (ext) {
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      'gif' => 'image/gif',
      'webp' => 'image/webp',
      _ => throw UnsupportedError('Unsupported image format: .$ext'),
    };
  }

  String _videoMime(String ext) {
    return switch (ext) {
      'mp4' => 'video/mp4',
      'webm' => 'video/webm',
      'mov' => 'video/quicktime',
      _ => throw UnsupportedError('Unsupported video format: .$ext'),
    };
  }
}

enum _MenuAction { edit, image, video, removeImage, removeVideo, delete }

class _MenuMedia extends StatelessWidget {
  const _MenuMedia({required this.item, required this.compact});
  final MenuItem item;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final image = item.imageUrl == null
        ? Container(
            color: scheme.surfaceContainerHighest,
            alignment: Alignment.center,
            child: Icon(
              Icons.fastfood_outlined,
              size: compact ? 48 : 42,
              color: scheme.onSurfaceVariant,
            ),
          )
        : Image.network(
            item.imageUrl!,
            fit: BoxFit.cover,
            errorBuilder: (_, _, _) => Container(
              color: scheme.surfaceContainerHighest,
              alignment: Alignment.center,
              child: const Icon(Icons.broken_image_outlined),
            ),
          );

    if (compact) return SizedBox(height: 150, child: image);
    return image;
  }
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(padding: const EdgeInsets.all(18), child: Text(message)),
  );
}

class _MenuItemDialog extends StatefulWidget {
  const _MenuItemDialog({required this.item, required this.categories});
  final MenuItem? item;
  final List<MenuCategory> categories;

  @override
  State<_MenuItemDialog> createState() => _MenuItemDialogState();
}

class _MenuItemDialogState extends State<_MenuItemDialog> {
  late final TextEditingController name;
  late final TextEditingController description;
  late final TextEditingController price;
  late String categoryId;
  late bool available;
  late List<MenuModifier> modifiers;

  @override
  void initState() {
    super.initState();
    final m = widget.item;
    name = TextEditingController(text: m?.name ?? '');
    description = TextEditingController(text: m?.description ?? '');
    price = TextEditingController(
      text: m == null ? '' : (m.priceCents / 100).toStringAsFixed(2),
    );
    categoryId = m?.categoryId ?? widget.categories.first.id;
    available = m?.available ?? true;
    modifiers = [...?m?.modifiers];
  }

  @override
  void dispose() {
    name.dispose();
    description.dispose();
    price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.item == null ? 'New menu item' : 'Edit menu item'),
    content: SizedBox(
      width: 520,
      child: SingleChildScrollView(
        child: Column(
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: description,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: price,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Price (MYR)'),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: categoryId,
              decoration: const InputDecoration(labelText: 'Category'),
              items: widget.categories
                  .map(
                    (c) => DropdownMenuItem(value: c.id, child: Text(c.name)),
                  )
                  .toList(),
              onChanged: (v) => setState(() => categoryId = v ?? categoryId),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Available'),
              value: available,
              onChanged: (v) => setState(() => available = v),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Modifiers',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                TextButton.icon(
                  onPressed: _addModifier,
                  icon: const Icon(Icons.add),
                  label: const Text('Modifier'),
                ),
              ],
            ),
            for (var i = 0; i < modifiers.length; i++)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(modifiers[i].name),
                subtitle: Text(
                  modifiers[i].priceDeltaCents == 0
                      ? 'No extra charge'
                      : '+${formatMoney(modifiers[i].priceDeltaCents)}',
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() => modifiers.removeAt(i)),
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(
          context,
          MenuItem(
            id: widget.item?.id ?? '',
            name: name.text.trim(),
            description: description.text.trim(),
            priceCents: ((double.tryParse(price.text) ?? -1) * 100).round(),
            categoryId: categoryId,
            available: available,
            imageUrl: widget.item?.imageUrl,
            imagePath: widget.item?.imagePath,
            videoUrl: widget.item?.videoUrl,
            videoPath: widget.item?.videoPath,
            modifiers: modifiers,
          ),
        ),
        child: const Text('Save'),
      ),
    ],
  );

  Future<void> _addModifier() async {
    final result = await showDialog<MenuModifier>(
      context: context,
      builder: (_) => const _ModifierDialog(),
    );
    if (result != null) setState(() => modifiers.add(result));
  }
}

class _ModifierDialog extends StatefulWidget {
  const _ModifierDialog();
  @override
  State<_ModifierDialog> createState() => _ModifierDialogState();
}

class _ModifierDialogState extends State<_ModifierDialog> {
  final name = TextEditingController();
  final price = TextEditingController(text: '0.00');

  @override
  void dispose() {
    name.dispose();
    price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Menu modifier'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: name,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: price,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Price delta (MYR)'),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          final clean = name.text.trim();
          if (clean.isEmpty) return;
          Navigator.pop(
            context,
            MenuModifier(
              id: clean.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_'),
              name: clean,
              priceDeltaCents: ((double.tryParse(price.text) ?? 0) * 100)
                  .round(),
            ),
          );
        },
        child: const Text('Add'),
      ),
    ],
  );
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
