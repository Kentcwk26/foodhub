import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../../core/constants/app_constants.dart';
import '../../domain/models/models.dart';

class UploadedMedia {
  const UploadedMedia({required this.url, required this.path});
  final String url;
  final String path;
}

class MenuRepository {
  MenuRepository(this.db, this.storage);
  final FirebaseFirestore db;
  final FirebaseStorage storage;

  CollectionReference<Map<String, dynamic>> get _categories =>
      db.collection('menuCategories');
  CollectionReference<Map<String, dynamic>> get _items =>
      db.collection('menuItems');

  Stream<List<MenuCategory>> watchCategories() => _categories
      .orderBy('name')
      .snapshots()
      .map((s) => s.docs.map(MenuCategory.fromDoc).toList());

  Stream<List<MenuItem>> watchAllItems() => _items
      .orderBy('name')
      .snapshots()
      .map((s) => s.docs.map(MenuItem.fromDoc).toList());

  Stream<List<MenuItem>> watchAvailableItems() =>
      _items.where('available', isEqualTo: true).snapshots().map((s) {
        final result = s.docs.map(MenuItem.fromDoc).toList();
        result.sort((a, b) => a.name.compareTo(b.name));
        return result;
      });

  Future<void> saveCategory(MenuCategory category) async {
    final name = category.name.trim();
    final code = category.code.trim().toUpperCase();

    if (name.isEmpty) {
      throw StateError('Category name is required.');
    }
    if (code.isEmpty) {
      throw StateError('Category code is required.');
    }
    if (!RegExp(r'^[A-Z0-9]{1,6}$').hasMatch(code)) {
      throw StateError(
        'Category code must contain only A-Z and 0-9, up to 6 characters.',
      );
    }

    final isNew = category.id.isEmpty;
    final ref = isNew ? _categories.doc() : _categories.doc(category.id);

    final duplicateCode = await _categories
        .where('code', isEqualTo: code)
        .limit(2)
        .get();
    final codeUsedByAnother = duplicateCode.docs.any((doc) => doc.id != ref.id);
    if (codeUsedByAnother) {
      throw StateError('Category code $code is already in use.');
    }

    if (!isNew) {
      final current = await ref.get();
      if (current.exists) {
        final data = current.data() ?? const <String, dynamic>{};
        final currentCode = (data['code'] as String? ?? '')
            .trim()
            .toUpperCase();

        // Once assigned, a category code is kept stable so existing menu
        // references such as SD01 do not become misleading.
        if (currentCode.isNotEmpty && currentCode != code) {
          throw StateError(
            'Category code cannot be changed after it has been assigned.',
          );
        }

        final unchanged =
            (data['name'] as String? ?? '').trim() == name &&
            currentCode == code;
        if (unchanged) {
          return;
        }
      }
    }

    await ref.set({
      'name': name,
      'code': code,
      'updatedAt': FieldValue.serverTimestamp(),
      if (isNew) 'createdAt': FieldValue.serverTimestamp(),
      if (isNew) 'lastSequence': 0,
    }, SetOptions(merge: true));
  }

  Future<void> deleteCategory(String id) => _categories.doc(id).delete();

  Future<void> saveItem(MenuItem item) async {
    final name = item.name.trim();
    final description = item.description.trim();
    final categoryId = item.categoryId.trim();

    if (name.isEmpty) {
      throw StateError('Menu item name is required.');
    }
    if (categoryId.isEmpty) {
      throw StateError('Menu item category is required.');
    }
    if (item.priceCents < 0) {
      throw StateError('Menu item price cannot be negative.');
    }
    if (item.modifiers.any((modifier) => modifier.name.trim().isEmpty)) {
      throw StateError('Modifier names cannot be empty.');
    }
    if (item.options.any((option) => option.name.trim().isEmpty)) {
      throw StateError('Option names cannot be empty.');
    }

    final categoryRef = _categories.doc(categoryId);
    final categoryDoc = await categoryRef.get();
    if (!categoryDoc.exists) {
      throw StateError('Selected menu category no longer exists.');
    }

    final categoryCode = (categoryDoc.data()?['code'] as String? ?? '')
        .trim()
        .toUpperCase();
    if (categoryCode.isEmpty) {
      throw StateError(
        'The selected category does not have a code yet. Edit the category and add its code first.',
      );
    }

    final isNew = item.id.isEmpty;
    final ref = isNew ? _items.doc() : _items.doc(item.id);
    final modifiers = item.modifiers.map((m) => m.toMap()).toList();
    final options = item.options.map((o) => o.toMap()).toList();

    Map<String, dynamic>? currentData;
    if (!isNew) {
      final current = await ref.get();
      if (current.exists) {
        currentData = current.data() ?? const <String, dynamic>{};
      }
    }

    final currentCode = (currentData?['code'] as String? ?? '')
        .trim()
        .toUpperCase();
    final currentCategoryId = (currentData?['categoryId'] as String? ?? '')
        .trim();

    final needsNewCode =
        isNew ||
        currentCode.isEmpty ||
        currentCategoryId != categoryId ||
        !currentCode.startsWith(categoryCode);

    if (currentData != null && !needsNewCode) {
      final currentModifiers = (currentData['modifiers'] as List? ?? const [])
          .map((value) => Map<String, dynamic>.from(value as Map))
          .toList();
      final currentOptions = (currentData['options'] as List? ?? const [])
          .map((value) => Map<String, dynamic>.from(value as Map))
          .toList();

      final unchanged =
          (currentData['name'] as String? ?? '').trim() == name &&
          (currentData['description'] as String? ?? '').trim() == description &&
          (currentData['priceCents'] as num?)?.round() == item.priceCents &&
          currentCategoryId == categoryId &&
          (currentData['available'] as bool? ?? true) == item.available &&
          currentData['imageUrl'] == item.imageUrl &&
          currentData['imagePath'] == item.imagePath &&
          currentData['videoUrl'] == item.videoUrl &&
          currentData['videoPath'] == item.videoPath &&
          _sameModifierMaps(currentModifiers, modifiers) &&
          _sameModifierMaps(currentOptions, options);

      if (unchanged) {
        return;
      }
    }

    final basePayload = <String, dynamic>{
      'name': name,
      'description': description,
      'priceCents': item.priceCents,
      'categoryId': categoryId,
      'available': item.available,
      'imageUrl': item.imageUrl,
      'imagePath': item.imagePath,
      'videoUrl': item.videoUrl,
      'videoPath': item.videoPath,
      'modifiers': modifiers,
      'options': options,
      'updatedAt': FieldValue.serverTimestamp(),
      if (isNew) 'createdAt': FieldValue.serverTimestamp(),
    };

    if (!needsNewCode) {
      await ref.set({
        ...basePayload,
        'code': currentCode,
      }, SetOptions(merge: true));
      return;
    }

    final observedMax = await _maxExistingSequence(categoryCode);

    await db.runTransaction((tx) async {
      // Keep the sequence counter inside menuCategories/{categoryId}.
      // Firestore transactions require every read before any write.
      final categoryInTransaction = await tx.get(categoryRef);
      if (!categoryInTransaction.exists) {
        throw StateError('Selected menu category no longer exists.');
      }

      final categoryData =
          categoryInTransaction.data() ?? const <String, dynamic>{};
      final transactionCategoryCode = (categoryData['code'] as String? ?? '')
          .trim()
          .toUpperCase();

      if (transactionCategoryCode.isEmpty) {
        throw StateError(
          'The selected category does not have a code yet. Edit the category and add its code first.',
        );
      }

      final storedLast = (categoryData['lastSequence'] as num?)?.round() ?? 0;
      final last = storedLast > observedMax ? storedLast : observedMax;
      final next = last + 1;
      final generatedCode =
          '$transactionCategoryCode${next.toString().padLeft(2, '0')}';

      tx.set(categoryRef, {
        'lastSequence': next,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      tx.set(ref, {
        ...basePayload,
        'code': generatedCode,
      }, SetOptions(merge: true));
    });
  }

  Future<int> _maxExistingSequence(String categoryCode) async {
    final prefix = categoryCode.trim().toUpperCase();
    if (prefix.isEmpty) return 0;

    final snapshot = await _items.orderBy('code').startAt([prefix]).endAt([
      '$prefix\uf8ff',
    ]).get();

    var maxSequence = 0;
    final pattern = RegExp('^${RegExp.escape(prefix)}(\\d+)\$');

    for (final doc in snapshot.docs) {
      final code = (doc.data()['code'] as String? ?? '').trim().toUpperCase();
      final match = pattern.firstMatch(code);
      if (match == null) continue;
      final sequence = int.tryParse(match.group(1) ?? '') ?? 0;
      if (sequence > maxSequence) {
        maxSequence = sequence;
      }
    }

    return maxSequence;
  }

  bool _sameModifierMaps(
    List<Map<String, dynamic>> current,
    List<Map<String, dynamic>> next,
  ) {
    if (current.length != next.length) return false;

    for (var i = 0; i < current.length; i++) {
      final a = current[i];
      final b = next[i];
      if (a['id'] != b['id'] ||
          (a['name'] as String? ?? '').trim() !=
              (b['name'] as String? ?? '').trim() ||
          (a['priceDeltaCents'] as num?)?.round() !=
              (b['priceDeltaCents'] as num?)?.round()) {
        return false;
      }
    }
    return true;
  }

  Future<void> setAvailability(String id, bool available) async {
    final ref = _items.doc(id);
    final current = await ref.get();
    if (!current.exists) {
      throw StateError('Menu item no longer exists.');
    }
    if ((current.data()?['available'] as bool? ?? true) == available) {
      return;
    }

    await ref.update({
      'available': available,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteItem(MenuItem item) async {
    if (item.imagePath != null) await _deleteStoragePath(item.imagePath!);
    if (item.videoPath != null) await _deleteStoragePath(item.videoPath!);
    await _items.doc(item.id).delete();
  }

  Future<UploadedMedia> uploadMedia({
    required Uint8List bytes,
    required String fileName,
    required String contentType,
  }) async {
    final isImage = contentType.toLowerCase().startsWith('image/');
    final isVideo = contentType.toLowerCase().startsWith('video/');
    if (!isImage && !isVideo) {
      throw StateError('Only image and video MIME types are supported.');
    }
    final maxBytes = isImage
        ? AppConstants.maxImageBytes
        : AppConstants.maxVideoBytes;
    if (bytes.length > maxBytes) {
      throw StateError(
        isImage
            ? 'Images are limited to 5 MB.'
            : 'Videos are limited to 25 MB.',
      );
    }
    final safeName = fileName.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path = 'menuMedia/${DateTime.now().millisecondsSinceEpoch}_$safeName';
    final ref = storage.ref(path);
    await ref.putData(bytes, SettableMetadata(contentType: contentType));
    return UploadedMedia(url: await ref.getDownloadURL(), path: path);
  }

  Future<void> removeImage(MenuItem item) async {
    final hasImage =
        (item.imageUrl?.isNotEmpty ?? false) ||
        (item.imagePath?.isNotEmpty ?? false);
    if (!hasImage) return;

    if (item.imagePath != null && item.imagePath!.isNotEmpty) {
      await _deleteStoragePath(item.imagePath!);
    }
    await _items.doc(item.id).update({
      'imageUrl': null,
      'imagePath': null,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> removeVideo(MenuItem item) async {
    final hasVideo =
        (item.videoUrl?.isNotEmpty ?? false) ||
        (item.videoPath?.isNotEmpty ?? false);
    if (!hasVideo) return;

    if (item.videoPath != null && item.videoPath!.isNotEmpty) {
      await _deleteStoragePath(item.videoPath!);
    }
    await _items.doc(item.id).update({
      'videoUrl': null,
      'videoPath': null,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> _deleteStoragePath(String path) async {
    try {
      await storage.ref(path).delete();
    } on FirebaseException catch (e) {
      if (e.code != 'object-not-found') rethrow;
    }
  }

  Future<void> seedSampleMenuIfEmpty() async {
    final existing = await _items.limit(1).get();
    if (existing.docs.isNotEmpty) return;
    final burgers = _categories.doc();
    final drinks = _categories.doc();
    final batch = db.batch();
    batch.set(burgers, {
      'name': 'Burgers',
      'code': 'BG',
      'lastSequence': 1,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(drinks, {
      'name': 'Drinks',
      'code': 'DR',
      'lastSequence': 1,
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
    batch.set(_items.doc(), {
      'code': 'BG01',
      'name': 'FoodHub Classic Burger',
      'description': 'Beef patty, cheese, vegetables and house sauce.',
      'priceCents': 1890,
      'categoryId': burgers.id,
      'available': true,
      'modifiers': [
        const MenuModifier(
          id: 'extra_patty',
          name: 'Extra patty',
          priceDeltaCents: 700,
        ).toMap(),
        const MenuModifier(
          id: 'extra_cheese',
          name: 'Extra cheese',
          priceDeltaCents: 250,
        ).toMap(),
        const MenuModifier(
          id: 'no_vegetables',
          name: 'No vegetables',
          priceDeltaCents: 0,
        ).toMap(),
        const MenuModifier(
          id: 'no_sauce',
          name: 'No sauce',
          priceDeltaCents: 0,
        ).toMap(),
      ],
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(_items.doc(), {
      'code': 'DR01',
      'name': 'Iced Lemon Tea',
      'description': 'Freshly brewed tea with lemon.',
      'priceCents': 650,
      'categoryId': drinks.id,
      'available': true,
      'modifiers': const [],
      'createdAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }
}
