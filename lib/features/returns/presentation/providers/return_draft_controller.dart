import 'package:flutter/foundation.dart';

import '../../../auth/presentation/providers/auth_controller.dart';
import '../../domain/entities/return_draft.dart';

class ReturnDraftController extends ChangeNotifier {
  ReturnDraftController(this.auth) {
    _account = auth.user?.accountKey;
    auth.addListener(_sessionChanged);
  }
  final AuthController auth;
  String? _account;
  int _version = 0;
  final List<ReturnDraft> _drafts = [];
  bool get authenticated => auth.isSignedIn;
  int get sessionVersion => _version;
  List<ReturnDraft> get drafts => List.unmodifiable(_drafts);
  void _sessionChanged() {
    final account = auth.user?.accountKey;
    if (account == _account) return;
    _account = account;
    _version++;
    _drafts.clear();
    notifyListeners();
  }

  void save(ReturnDraft draft, {required int sessionVersion}) {
    if (!authenticated || sessionVersion != _version) {
      throw StateError('Tu sesión cambió. Vuelve a preparar la solicitud.');
    }
    _drafts.removeWhere((d) => d.id == draft.id);
    _drafts.insert(0, draft);
    notifyListeners();
  }

  @override
  void dispose() {
    auth.removeListener(_sessionChanged);
    super.dispose();
  }
}
