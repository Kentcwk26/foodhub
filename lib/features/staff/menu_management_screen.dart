import 'dart:typed_data';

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
        maxWidth: 1400,
        children: [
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
                        m.description.toLowerCase().contains(q) ||
                        m.code.toLowerCase().contains(q)) &&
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

              return LayoutBuilder(
                builder: (context, constraints) {
                  const spacing = 12.0;
                  final columnCount = constraints.maxWidth >= 1000 ? 4 : 2;
                  final itemWidth =
                      (constraints.maxWidth - ((columnCount - 1) * spacing)) /
                      columnCount;

                  return Wrap(
                    spacing: spacing,
                    runSpacing: spacing,
                    children: [
                      for (final item in filtered)
                        SizedBox(
                          width: itemWidth,
                          child: _MenuItemCard(
                            item: item,
                            categories: categories,
                            onEdit: () => _editItem(context, categories, item),
                            onDuplicate: () =>
                                _duplicateItem(context, categories, item),
                          ),
                        ),
                    ],
                  );
                },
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
    final result = await showDialog<_MenuItemDialogResult>(
      context: context,
      builder: (_) => _MenuItemDialog(item: item, categories: categories),
    );
    if (result == null || !context.mounted) return;
    try {
      final repository = ref.read(menuRepositoryProvider);
      var menuItem = result.item;

      if (result.imageBytes != null &&
          result.imageFileName != null &&
          result.imageContentType != null) {
        final uploaded = await repository.uploadMedia(
          bytes: result.imageBytes!,
          fileName: result.imageFileName!,
          contentType: result.imageContentType!,
        );
        menuItem = _menuItemWithImage(
          menuItem,
          imageUrl: uploaded.url,
          imagePath: uploaded.path,
        );
      }

      await repository.saveItem(menuItem);
    } catch (e) {
      await showError(context, e);
    }
  }

  Future<void> _duplicateItem(
    BuildContext context,
    List<MenuCategory> categories,
    MenuItem source,
  ) async {
    final result = await showDialog<_MenuItemDialogResult>(
      context: context,
      builder: (_) => _MenuItemDialog(
        item: null,
        initialItem: source,
        title: 'Duplicate menu item',
        categories: categories,
      ),
    );
    if (result == null || !context.mounted) return;

    try {
      final repository = ref.read(menuRepositoryProvider);
      var menuItem = result.item;

      if (result.imageBytes != null &&
          result.imageFileName != null &&
          result.imageContentType != null) {
        final uploaded = await repository.uploadMedia(
          bytes: result.imageBytes!,
          fileName: result.imageFileName!,
          contentType: result.imageContentType!,
        );
        menuItem = _menuItemWithImage(
          menuItem,
          imageUrl: uploaded.url,
          imagePath: uploaded.path,
        );
      }

      await repository.saveItem(menuItem);
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('${menuItem.name} duplicated.')));
    } catch (e) {
      await showError(context, e);
    }
  }
}

MenuItem _menuItemWithImage(
  MenuItem item, {
  required String imageUrl,
  required String imagePath,
}) {
  return MenuItem(
    id: item.id,
    name: item.name,
    description: item.description,
    priceCents: item.priceCents,
    categoryId: item.categoryId,
    available: item.available,
    code: item.code,
    imageUrl: imageUrl,
    imagePath: imagePath,
    videoUrl: item.videoUrl,
    videoPath: item.videoPath,
    modifiers: item.modifiers,
    options: item.options,
  );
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
            hintText: 'Search name, description or menu code',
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
              (c) => DropdownMenuItem<String?>(
                value: c.id,
                child: Text(
                  c.code.trim().isEmpty ? c.name : '${c.code} · ${c.name}',
                ),
              ),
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
            Expanded(child: searchBox),
            const SizedBox(width: 10),
            SizedBox(width: 220, child: category),
            const SizedBox(width: 10),
            SizedBox(width: 170, child: available),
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
                      'Each category has a stable code used to generate menu codes.',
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
                      label: const Text('Add'),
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
                      label: Text(
                        c.code.trim().isEmpty
                            ? c.name
                            : '${c.code} · ${c.name}',
                      ),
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
    final result = await showDialog<MenuCategory>(
      context: context,
      builder: (_) => const _CategoryDialog(),
    );
    if (result == null || !context.mounted) return;

    try {
      await ref.read(menuRepositoryProvider).saveCategory(result);
    } catch (e) {
      if (context.mounted) await showError(context, e);
    }
  }

  Future<void> _rename(
    BuildContext context,
    WidgetRef ref,
    MenuCategory category,
  ) async {
    final result = await showDialog<MenuCategory>(
      context: context,
      builder: (_) => _CategoryDialog(category: category),
    );
    if (result == null || !context.mounted) return;

    try {
      await ref.read(menuRepositoryProvider).saveCategory(result);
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

class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({this.category});

  final MenuCategory? category;

  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  late final TextEditingController name;
  late final TextEditingController code;

  @override
  void initState() {
    super.initState();
    name = TextEditingController(text: widget.category?.name ?? '');
    code = TextEditingController(text: widget.category?.code ?? '');
  }

  @override
  void dispose() {
    name.dispose();
    code.dispose();
    super.dispose();
  }

  String get _normalizedCode => code.text.trim().toUpperCase();

  bool get _validCode => RegExp(r'^[A-Z0-9]{1,6}$').hasMatch(_normalizedCode);

  bool get _hasValidInput => name.text.trim().isNotEmpty && _validCode;

  bool get _hasChanges {
    final existing = widget.category;
    if (existing == null) return _hasValidInput;

    return existing.name.trim() != name.text.trim() ||
        existing.code.trim().toUpperCase() != _normalizedCode;
  }

  bool get _canSave => _hasValidInput && _hasChanges;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.category == null ? 'New category' : 'Edit category'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: name,
          autofocus: widget.category == null,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Category name',
            hintText: 'e.g. Sides',
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: code,
          readOnly: widget.category?.code.trim().isNotEmpty == true,
          textCapitalization: TextCapitalization.characters,
          maxLength: 6,
          decoration: InputDecoration(
            labelText: 'Category code',
            hintText: 'e.g. SD',
            helperText: widget.category?.code.trim().isNotEmpty == true
                ? 'Code is locked after the creation'
                : 'Used to generate menu codes such as SD01, SD02, etc',
            errorText: code.text.trim().isNotEmpty && !_validCode
                ? 'Use only A-Z and 0-9.'
                : null,
          ),
          onChanged: (_) => setState(() {}),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _canSave
            ? () => Navigator.pop(
                context,
                MenuCategory(
                  id: widget.category?.id ?? '',
                  name: name.text.trim(),
                  code: _normalizedCode,
                  createdAt: widget.category?.createdAt,
                  updatedAt: widget.category?.updatedAt,
                ),
              )
            : null,
        child: const Text('Save'),
      ),
    ],
  );
}

class _MenuItemCard extends ConsumerWidget {
  const _MenuItemCard({
    required this.item,
    required this.categories,
    required this.onEdit,
    required this.onDuplicate,
  });

  final MenuItem item;
  final List<MenuCategory> categories;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;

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
                            [
                              if (item.code.trim().isNotEmpty) item.code.trim(),
                              category,
                              formatMoney(item.priceCents),
                            ].join(' • '),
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

                if (item.modifiers.isNotEmpty || item.options.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final modifier in item.modifiers.take(2))
                        Chip(
                          avatar: const Icon(
                            Icons.radio_button_checked,
                            size: 14,
                          ),
                          visualDensity: VisualDensity.compact,
                          label: Text(modifier.name),
                        ),
                      for (final option in item.options.take(2))
                        Chip(
                          avatar: const Icon(
                            Icons.check_box_outlined,
                            size: 14,
                          ),
                          visualDensity: VisualDensity.compact,
                          label: Text(option.name),
                        ),
                      if (item.modifiers.length + item.options.length > 4)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            '+${item.modifiers.length + item.options.length - 4}',
                          ),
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
                          value: _MenuAction.duplicate,
                          child: ListTile(
                            leading: Icon(Icons.copy_outlined),
                            title: Text('Duplicate item'),
                          ),
                        ),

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

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: 210, child: media),
              details,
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

      case _MenuAction.duplicate:
        onDuplicate();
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
              options: item.options,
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

enum _MenuAction {
  edit,
  duplicate,
  image,
  video,
  removeImage,
  removeVideo,
  delete,
}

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
            gaplessPlayback: true,
            webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
            errorBuilder: (_, _, _) => Container(
              color: scheme.surfaceContainerHighest,
              alignment: Alignment.center,
              child: const Icon(Icons.broken_image_outlined),
            ),
          );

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

class _MenuItemDialogResult {
  const _MenuItemDialogResult({
    required this.item,
    this.imageBytes,
    this.imageFileName,
    this.imageContentType,
  });

  final MenuItem item;
  final Uint8List? imageBytes;
  final String? imageFileName;
  final String? imageContentType;
}

class _MenuItemDialog extends StatefulWidget {
  const _MenuItemDialog({
    required this.item,
    required this.categories,
    this.initialItem,
    this.title,
  });

  final MenuItem? item;
  final MenuItem? initialItem;
  final String? title;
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
  late List<MenuOption> options;
  Uint8List? selectedImageBytes;
  String? selectedImageFileName;
  String? selectedImageContentType;

  @override
  void initState() {
    super.initState();
    final m = widget.item ?? widget.initialItem;
    final isDuplicate = widget.item == null && widget.initialItem != null;
    name = TextEditingController(
      text: m == null
          ? ''
          : isDuplicate
          ? '${m.name} Copy'
          : m.name,
    );
    description = TextEditingController(text: m?.description ?? '');
    price = TextEditingController(
      text: m == null ? '' : (m.priceCents / 100).toStringAsFixed(2),
    );
    categoryId = m?.categoryId ?? widget.categories.first.id;
    available = m?.available ?? true;
    modifiers = [...?m?.modifiers];
    options = [...?m?.options];
  }

  @override
  void dispose() {
    name.dispose();
    description.dispose();
    price.dispose();
    super.dispose();
  }

  int? get _priceCents {
    final parsed = double.tryParse(price.text.trim());
    if (parsed == null || parsed < 0) return null;
    return (parsed * 100).round();
  }

  bool _sameModifiers(List<MenuModifier> a, List<MenuModifier> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].name.trim() != b[i].name.trim() ||
          a[i].priceDeltaCents != b[i].priceDeltaCents) {
        return false;
      }
    }
    return true;
  }

  bool _sameOptions(List<MenuOption> a, List<MenuOption> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id ||
          a[i].name.trim() != b[i].name.trim() ||
          a[i].priceDeltaCents != b[i].priceDeltaCents ||
          a[i].group.trim() != b[i].group.trim()) {
        return false;
      }
    }
    return true;
  }

  bool get _hasValidInput =>
      name.text.trim().isNotEmpty &&
      categoryId.trim().isNotEmpty &&
      _priceCents != null;

  bool get _hasChanges {
    final existing = widget.item;
    if (existing == null) return _hasValidInput;
    return existing.name.trim() != name.text.trim() ||
        existing.description.trim() != description.text.trim() ||
        existing.priceCents != _priceCents ||
        existing.categoryId != categoryId ||
        existing.available != available ||
        selectedImageBytes != null ||
        !_sameModifiers(existing.modifiers, modifiers) ||
        !_sameOptions(existing.options, options);
  }

  bool get _canSave => _hasValidInput && _hasChanges;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.title ??
          (widget.item == null ? 'New menu item' : 'Edit menu item'),
    ),
    content: SizedBox(
      width: 680,
      child: SingleChildScrollView(
        child: Column(
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 560;

                final imagePanel = SizedBox(
                  width: compact ? double.infinity : 210,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: AspectRatio(
                          aspectRatio: compact ? 16 / 9 : 1,
                          child: _DialogMenuImage(
                            imageBytes: selectedImageBytes,
                            imageUrl: widget.item?.imageUrl,
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _pickImage,
                        icon: const Icon(Icons.image_outlined),
                        label: Text(
                          selectedImageBytes != null ||
                                  widget.item?.imageUrl != null
                              ? 'Replace image'
                              : 'Upload image',
                        ),
                      ),
                    ],
                  ),
                );

                final details = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      initialValue: widget.item?.code ?? '',
                      readOnly: true,
                      decoration: InputDecoration(
                        labelText: 'Menu code',
                        hintText: widget.item == null
                            ? 'Generated when saved'
                            : null,
                        helperText: widget.item == null
                            ? 'Generated automatically from the selected category.'
                            : 'Read only. A new code is generated only if the category changes.',
                      ),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: name,
                      decoration: const InputDecoration(labelText: 'Name'),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: description,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Description',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: price,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Price (MYR)',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 10),
                    DropdownButtonFormField<String>(
                      initialValue: categoryId,
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: widget.categories
                          .map(
                            (c) => DropdownMenuItem(
                              value: c.id,
                              child: Text(
                                c.code.trim().isEmpty
                                    ? c.name
                                    : '${c.code} · ${c.name}',
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) =>
                          setState(() => categoryId = v ?? categoryId),
                    ),
                  ],
                );

                if (compact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [imagePanel, const SizedBox(height: 16), details],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    imagePanel,
                    const SizedBox(width: 18),
                    Expanded(child: details),
                  ],
                );
              },
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14.0),
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Available'),
                value: available,
                onChanged: (v) => setState(() => available = v),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Modifiers',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        'Choose one',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: _addModifier,
                  icon: const Icon(Icons.add),
                  label: const Text('Add'),
                ),
              ],
            ),
            for (var i = 0; i < modifiers.length; i++)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.radio_button_checked, size: 20),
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
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Options',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(
                        'Choose one per group; combine different groups',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: _addOption,
                  icon: const Icon(Icons.add),
                  label: const Text('Add'),
                ),
              ],
            ),
            for (var i = 0; i < options.length; i++)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.check_box_outlined, size: 20),
                title: Text(options[i].name),
                subtitle: Text(
                  [
                    if (options[i].group.trim().isNotEmpty)
                      options[i].group.trim(),
                    options[i].priceDeltaCents == 0
                        ? 'No extra charge'
                        : '+${formatMoney(options[i].priceDeltaCents)}',
                  ].join(' • '),
                ),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() => options.removeAt(i)),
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
        onPressed: _canSave
            ? () => Navigator.pop(
                context,
                _MenuItemDialogResult(
                  item: MenuItem(
                    id: widget.item?.id ?? '',
                    name: name.text.trim(),
                    description: description.text.trim(),
                    priceCents: _priceCents!,
                    categoryId: categoryId,
                    available: available,
                    code: widget.item?.code ?? '',
                    imageUrl: widget.item?.imageUrl,
                    imagePath: widget.item?.imagePath,
                    videoUrl: widget.item?.videoUrl,
                    videoPath: widget.item?.videoPath,
                    modifiers: modifiers,
                    options: options,
                  ),
                  imageBytes: selectedImageBytes,
                  imageFileName: selectedImageFileName,
                  imageContentType: selectedImageContentType,
                ),
              )
            : null,
        child: const Text('Save'),
      ),
    ],
  );

  Future<void> _pickImage() async {
    try {
      final file = await FilePicker.pickFile(type: FileType.image);
      if (file == null) return;

      final ext = _extensionFromName(file.name);
      final mime = _imageMime(ext);
      final bytes = await file.readAsBytes();

      if (!mounted) return;
      setState(() {
        selectedImageBytes = bytes;
        selectedImageFileName = file.name;
        selectedImageContentType = mime;
      });
    } catch (e) {
      if (mounted) {
        await showError(context, e);
      }
    }
  }

  String _extensionFromName(String fileName) {
    final dotIndex = fileName.lastIndexOf('.');
    if (dotIndex == -1 || dotIndex == fileName.length - 1) return '';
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

  Future<void> _addModifier() async {
    final result = await showDialog<MenuModifier>(
      context: context,
      builder: (_) => const _ModifierDialog(),
    );
    if (result != null) setState(() => modifiers.add(result));
  }

  Future<void> _addOption() async {
    final result = await showDialog<MenuOption>(
      context: context,
      builder: (_) => const _OptionDialog(),
    );
    if (result != null) setState(() => options.add(result));
  }
}

class _DialogMenuImage extends StatelessWidget {
  const _DialogMenuImage({required this.imageBytes, required this.imageUrl});

  final Uint8List? imageBytes;
  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget placeholder() => Container(
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(
        Icons.fastfood_outlined,
        size: 52,
        color: scheme.onSurfaceVariant,
      ),
    );

    if (imageBytes != null) {
      return Image.memory(
        imageBytes!,
        fit: BoxFit.cover,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => placeholder(),
      );
    }

    final url = imageUrl?.trim();
    if (url == null || url.isEmpty) return placeholder();

    return Image.network(
      url,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
      errorBuilder: (_, _, _) => placeholder(),
    );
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
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: price,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Price delta (MYR)'),
          onChanged: (_) => setState(() {}),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed:
            name.text.trim().isNotEmpty &&
                double.tryParse(price.text.trim()) != null
            ? () {
                final clean = name.text.trim();
                Navigator.pop(
                  context,
                  MenuModifier(
                    id: clean.toLowerCase().replaceAll(
                      RegExp(r'[^a-z0-9]+'),
                      '_',
                    ),
                    name: clean,
                    priceDeltaCents: (double.parse(price.text.trim()) * 100)
                        .round(),
                  ),
                );
              }
            : null,
        child: const Text('Add'),
      ),
    ],
  );
}

class _OptionDialog extends StatefulWidget {
  const _OptionDialog();

  @override
  State<_OptionDialog> createState() => _OptionDialogState();
}

class _OptionDialogState extends State<_OptionDialog> {
  final group = TextEditingController();
  final name = TextEditingController();
  final price = TextEditingController(text: '0.00');

  @override
  void dispose() {
    group.dispose();
    name.dispose();
    price.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Menu option'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: group,
          decoration: const InputDecoration(
            labelText: 'Option group',
            hintText: 'e.g. Spaghetti, Coleslaw, Fries',
            helperText: 'Only one option can be selected from the same group.',
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: name,
          decoration: const InputDecoration(labelText: 'Name'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: price,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Price delta (MYR)'),
          onChanged: (_) => setState(() {}),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed:
            group.text.trim().isNotEmpty &&
                name.text.trim().isNotEmpty &&
                double.tryParse(price.text.trim()) != null
            ? () {
                final clean = name.text.trim();
                Navigator.pop(
                  context,
                  MenuOption(
                    id: '${group.text.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}_${clean.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}',
                    name: clean,
                    priceDeltaCents: (double.parse(price.text.trim()) * 100)
                        .round(),
                    group: group.text.trim(),
                  ),
                );
              }
            : null,
        child: const Text('Add'),
      ),
    ],
  );
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
