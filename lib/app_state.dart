import 'package:flutter/material.dart';

// This simple class will act as a global flag to solve our
// "race condition" bug.
class AppStateProvider with ChangeNotifier {
  bool _isPasswordRecovery = false;

  bool get isPasswordRecovery => _isPasswordRecovery;

  void setPasswordRecovery(bool value) {
    _isPasswordRecovery = value;
    notifyListeners();
  }
}