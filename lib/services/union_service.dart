// lib/services/union_service.dart
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:pastor_report/models/union_model.dart';

class UnionService {
  static final UnionService instance = UnionService._internal();
  factory UnionService() => instance;
  UnionService._internal();

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final String _unionsCollection = 'unions';

  Future<List<Union>> getAllUnions() async {
    try {
      final snapshot =
          await _firestore.collection(_unionsCollection).orderBy('name').get();
      return snapshot.docs.map((doc) => Union.fromMap(doc.data(), doc.id)).toList();
    } catch (e) {
      throw 'Failed to fetch unions: $e';
    }
  }

  Future<Union?> getUnionById(String id) async {
    try {
      final doc = await _firestore.collection(_unionsCollection).doc(id).get();
      if (!doc.exists) return null;
      return Union.fromMap(doc.data()!, doc.id);
    } catch (e) {
      throw 'Failed to fetch union: $e';
    }
  }

  Future<String> addUnion(Union union) async {
    try {
      final docRef =
          await _firestore.collection(_unionsCollection).add(union.toMap());
      return docRef.id;
    } catch (e) {
      throw 'Failed to add union: $e';
    }
  }

  // Explicitly FieldValue.delete() the optional fields when cleared, rather
  // than omitting them, so the resulting document still satisfies
  // isValidUnion's hasOnly allow-list (an `update()` validates the full
  // resulting document, not just the patched keys).
  Future<void> updateUnion(Union union) async {
    try {
      await _firestore.collection(_unionsCollection).doc(union.id).update({
        'name': union.name,
        'code': union.code,
        'isActive': union.isActive,
        'country': (union.country != null && union.country!.isNotEmpty)
            ? union.country
            : FieldValue.delete(),
        'headquarters':
            (union.headquarters != null && union.headquarters!.isNotEmpty)
                ? union.headquarters
                : FieldValue.delete(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      throw 'Failed to update union: $e';
    }
  }

  Future<void> deleteUnion(String unionId) async {
    try {
      await _firestore.collection(_unionsCollection).doc(unionId).delete();
    } catch (e) {
      throw 'Failed to delete union: $e';
    }
  }
}
