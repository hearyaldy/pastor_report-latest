// lib/providers/union_provider.dart
import 'package:flutter/material.dart';
import 'package:pastor_report/models/union_model.dart';
import 'package:pastor_report/services/union_service.dart';

class UnionProvider with ChangeNotifier {
  final UnionService _unionService = UnionService();

  bool _isLoading = false;
  String? _errorMessage;
  List<Union> _unions = [];

  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;
  List<Union> get unions => _unions;

  void _setLoading(bool loading) {
    _isLoading = loading;
    notifyListeners();
  }

  void _setError(String? message) {
    _errorMessage = message;
    notifyListeners();
  }

  Future<void> loadUnions() async {
    _setLoading(true);
    try {
      _unions = await _unionService.getAllUnions();
      _setError(null);
    } catch (e) {
      _setError('Failed to load unions: $e');
    }
    _setLoading(false);
  }

  Future<void> addUnion(Union union) async {
    _setLoading(true);
    try {
      await _unionService.addUnion(union);
      await loadUnions();
    } catch (e) {
      _setError('Failed to add union: $e');
    }
    _setLoading(false);
  }

  Future<void> updateUnion(Union union) async {
    _setLoading(true);
    try {
      await _unionService.updateUnion(union);
      await loadUnions();
    } catch (e) {
      _setError('Failed to update union: $e');
    }
    _setLoading(false);
  }

  Future<void> deleteUnion(String unionId) async {
    _setLoading(true);
    try {
      await _unionService.deleteUnion(unionId);
      await loadUnions();
    } catch (e) {
      _setError('Failed to delete union: $e');
    }
    _setLoading(false);
  }
}
