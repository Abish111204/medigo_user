// lib/app_state.dart
import 'package:flutter/foundation.dart';

class AppState extends ChangeNotifier {
  int _pageIndex = 0;
  bool _isRecoveringPassword = false;

  // Page index used by bottom navigation or routing
  int get pageIndex => _pageIndex;
  void setPageIndex(int index) {
    if (_pageIndex == index) return;
    _pageIndex = index;
    notifyListeners();
  }

  // Password recovery flag used by reset flow
  bool get isRecoveringPassword => _isRecoveringPassword;
  void setPasswordRecovery(bool value) {
    if (_isRecoveringPassword == value) return;
    _isRecoveringPassword = value;
    notifyListeners();
  }
}
