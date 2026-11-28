// lib/models/union_model.dart
import 'package:cloud_firestore/cloud_firestore.dart';

/// A Union sits above Mission in the church hierarchy
/// (Union -> Mission -> Region -> District -> Church).
///
/// Field shape is shared with the companion React/web app and enforced by
/// `firestore.rules` (`isValidUnion`): exactly `name`, `code`, `isActive`,
/// `createdAt`, `updatedAt`, plus optional `country`/`headquarters`. No other
/// fields are allowed on this document.
class Union {
  final String id;
  final String name;
  final String code;
  final String? country;
  final String? headquarters;
  final bool isActive;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  Union({
    required this.id,
    required this.name,
    required this.code,
    this.country,
    this.headquarters,
    this.isActive = true,
    this.createdAt,
    this.updatedAt,
  });

  factory Union.fromMap(Map<String, dynamic> map, String id) {
    return Union(
      id: id,
      name: map['name'] ?? '',
      code: map['code'] ?? '',
      country: map['country'],
      headquarters: map['headquarters'],
      isActive: map['isActive'] ?? true,
      createdAt: (map['createdAt'] as Timestamp?)?.toDate(),
      updatedAt: (map['updatedAt'] as Timestamp?)?.toDate(),
    );
  }

  /// Matches `isValidUnion`'s `hasOnly` allow-list exactly — optional fields
  /// are omitted entirely when unset, never written as null.
  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      'name': name,
      'code': code,
      'isActive': isActive,
      'createdAt': createdAt != null
          ? Timestamp.fromDate(createdAt!)
          : FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (country != null && country!.isNotEmpty) map['country'] = country;
    if (headquarters != null && headquarters!.isNotEmpty) {
      map['headquarters'] = headquarters;
    }
    return map;
  }

  Union copyWith({
    String? name,
    String? code,
    String? country,
    String? headquarters,
    bool? isActive,
  }) {
    return Union(
      id: id,
      name: name ?? this.name,
      code: code ?? this.code,
      country: country ?? this.country,
      headquarters: headquarters ?? this.headquarters,
      isActive: isActive ?? this.isActive,
      createdAt: createdAt,
      updatedAt: DateTime.now(),
    );
  }
}
