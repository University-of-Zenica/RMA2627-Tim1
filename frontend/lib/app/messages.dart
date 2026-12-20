import 'package:flutter/material.dart';

extension ContextActions on BuildContext {
  /// Shows [message] in a snackbar at the bottom of the screen.
  void showMessage(String message) =>
      ScaffoldMessenger.of(this).showSnackBar(SnackBar(content: Text(message)));

  /// Opens [screen] on top of the current one and returns its result.
  Future<T?> open<T>(Widget screen) =>
      Navigator.of(this).push<T>(MaterialPageRoute(builder: (_) => screen));
}
