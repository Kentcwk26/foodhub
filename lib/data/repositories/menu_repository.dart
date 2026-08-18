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
    final ref = category.id.isEmpty
        ? _categories.doc()
        : _categories.doc(category.id);
    await ref.set({
      'name': category.name.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
      if (category.id.isEmpty) 'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> deleteCategory(String id) => _categories.doc(id).delete();

  Future<void> saveItem(MenuItem item) async {
    if (item.name.trim().isEmpty)
      throw StateError('Menu item name is required.');
    if (item.priceCents < 0)
      throw StateError('Menu item price cannot be negative.');
    final ref = item.id.isEmpty ? _items.doc() : _items.doc(item.id);
    await ref.set({
      'name': item.name.trim(),
      'description': item.description.trim(),
      'priceCents': item.priceCents,
      'categoryId': item.categoryId,
      'available': item.available,
      'imageUrl': item.imageUrl,
      'imagePath': item.imagePath,
      'videoUrl': item.videoUrl,
      'videoPath': item.videoPath,
      'modifiers': item.modifiers.map((m) => m.toMap()).toList(),
      'updatedAt': FieldValue.serverTimestamp(),
      if (item.id.isEmpty) 'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> setAvailability(String id, bool available) =>
      _items.doc(id).update({
        'available': available,
        'updatedAt': FieldValue.serverTimestamp(),
      });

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
    if (item.imagePath != null) await _deleteStoragePath(item.imagePath!);
    await _items.doc(item.id).update({
      'imageUrl': null,
      'imagePath': null,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> removeVideo(MenuItem item) async {
    if (item.videoPath != null) await _deleteStoragePath(item.videoPath!);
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
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(drinks, {
      'name': 'Drinks',
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.set(_items.doc(), {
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
