import 'package:flutter/material.dart';

import '../../../../app/store/shop_scope.dart';
import '../../../../shared/widgets/account_layout.dart';
import '../../../../shared/widgets/customer_status.dart';
import '../../../../shared/widgets/shop_layout.dart';
import '../../../customer/domain/customer_models.dart';
import '../../../customer/presentation/customer_controller.dart';
import '../../../products/domain/entities/product.dart';
import '../../../products/presentation/widgets/rating_star.dart';

class ReviewFormPage extends StatefulWidget {
  const ReviewFormPage({super.key, required this.product});
  final Product product;

  @override
  State<ReviewFormPage> createState() => _ReviewFormPageState();
}

class _ReviewFormPageState extends State<ReviewFormPage> {
  final _form = GlobalKey<FormState>();
  final _comment = TextEditingController();
  final _commentFocus = FocusNode();
  CustomerController? _remote;
  int? _session;
  int _request = 0;
  int _rating = 0;
  bool _bound = false;
  bool _initialized = false;
  bool _pendingLoad = false;
  bool _saving = false;
  String? _ratingError;
  String? _commentError;
  String? _localError;
  CustomerApiFailure? _failure;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final remote = ShopScope.of(context).customer;
    if (_bound && identical(remote, _remote)) return;
    _bound = true;
    _remote?.removeListener(_onRemoteChanged);
    _remote = remote;
    _session = remote?.sessionVersion;
    remote?.addListener(_onRemoteChanged);
    _resetDraft();
    _queueLoad();
    if (remote == null) _prefill();
  }

  @override
  void didUpdateWidget(covariant ReviewFormPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.product.id != widget.product.id ||
        oldWidget.product.slug != widget.product.slug) {
      _resetDraft();
      _queueLoad();
      if (_remote == null) _prefill();
    }
  }

  void _resetDraft() {
    _initialized = false;
    _rating = 0;
    _comment.clear();
    _ratingError = _commentError = _localError = null;
    _failure = null;
    _saving = false;
  }

  void _prefill() {
    if (_initialized) return;
    final remote = _remote;
    if (remote != null) {
      final state = remote.reviewState(widget.product.id);
      if (!remote.authenticated ||
          state.loading ||
          state.error != null ||
          state.summary == null) {
        return;
      }
    }
    final review = remote == null
        ? ShopScope.of(context).reviewFor(widget.product.id)
        : remote.reviewState(widget.product.id).summary?.mine;
    _rating = review?.rating ?? 0;
    _comment.text = review?.comment ?? '';
    _initialized = true;
  }

  void _onRemoteChanged() {
    if (!mounted) return;
    if (_session != _remote?.sessionVersion) {
      _session = _remote?.sessionVersion;
      _resetDraft();
      _queueLoad();
    }
    if (!_pendingLoad && !_initialized) _prefill();
    setState(() {});
  }

  void _queueLoad() {
    final remote = _remote;
    final product = widget.product;
    final request = ++_request;
    _pendingLoad = remote?.authenticated == true;
    if (!_pendingLoad) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || request != _request) return;
      await remote!.loadProductReviews(product, refresh: true);
      if (!mounted || request != _request) return;
      setState(() {
        _pendingLoad = false;
        if (remote.reviewState(product.id).error == null) _prefill();
      });
    });
  }

  Future<void> _retry() async {
    final remote = _remote;
    if (remote == null || _saving) return;
    final request = ++_request;
    setState(() {
      _failure = null;
      _pendingLoad = true;
    });
    await remote.loadProductReviews(widget.product, refresh: true);
    if (!mounted || request != _request) return;
    setState(() {
      _pendingLoad = false;
      if (remote.reviewState(widget.product.id).error == null) _prefill();
    });
  }

  bool get _canEdit {
    final remote = _remote;
    if (remote == null) return true;
    final state = remote.reviewState(widget.product.id);
    final summary = state.summary;
    return remote.authenticated &&
        !_pendingLoad &&
        !state.loading &&
        state.error == null &&
        _failure?.documentsPending != true &&
        _failure?.statusCode != 401 &&
        _failure?.statusCode != 403 &&
        (summary?.canReview == true ||
            (summary?.state == 'publicada' &&
                summary?.mine?.productActive == true));
  }

  Future<void> _save() async {
    final remote = _remote;
    if (_saving || (remote?.reviewBusy ?? false) || !_canEdit) return;
    final shop = ShopScope.of(context);
    final session = _session;
    final request = _request;
    setState(() {
      _ratingError = _rating < 1 || _rating > 5
          ? 'Selecciona una valoración.'
          : null;
      _commentError = _localError = null;
      _failure = null;
    });
    if (!_form.currentState!.validate() || _ratingError != null) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    try {
      await shop.saveReview(
        productId: widget.product.id,
        rating: _rating,
        comment: _comment.text.trim(),
      );
      if (mounted &&
          session == _session &&
          request == _request &&
          identical(remote, _remote)) {
        Navigator.pop(context);
      }
    } on CustomerApiFailure catch (error) {
      if (!mounted ||
          session != _session ||
          request != _request ||
          !identical(remote, _remote)) {
        return;
      }
      setState(() {
        _failure = error;
        _ratingError = error.fields['valoracion'];
        _commentError = error.fields['comentario'];
      });
      if (_commentError != null) _commentFocus.requestFocus();
    } catch (error) {
      if (!mounted ||
          session != _session ||
          request != _request ||
          !identical(remote, _remote)) {
        return;
      }
      setState(() {
        _localError = error is StateError
            ? error.message
            : error is ArgumentError
            ? error.message.toString()
            : 'No se pudo guardar la reseña. Inténtalo de nuevo.';
      });
    } finally {
      if (mounted &&
          session == _session &&
          request == _request &&
          identical(remote, _remote)) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  void dispose() {
    _remote?.removeListener(_onRemoteChanged);
    _comment.dispose();
    _commentFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final remote = _remote;
    final state = remote?.reviewState(widget.product.id);
    final summary = state?.summary;
    final loading = _pendingLoad || (state?.loading ?? false);
    final busy = _saving || (remote?.reviewBusy ?? false);
    final minimum = remote == null ? 3 : 10;
    return PopScope(
      canPop: !_saving,
      child: Scaffold(
        appBar: AppBar(title: const Text('Tu reseña')),
        body: SafeArea(
          child: ShopWidth(
            child: Form(
              key: _form,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      widget.product.name,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 24),
                    if (remote != null)
                      CustomerStatus(
                        controller: remote,
                        loading: remote.authenticated && loading,
                        error: _failure ?? state?.error,
                        onRetry: busy ? null : _retry,
                      ),
                    if (remote != null &&
                        remote.authenticated &&
                        !loading &&
                        state?.error == null)
                      if (summary?.state == 'retirada')
                        const AccountCard(
                          child: Text('Tu reseña fue retirada por moderación.'),
                        )
                      else if (summary?.state == 'sin_compra')
                        const Text(
                          'Podrás opinar cuando compres y recibas este producto.',
                        )
                      else if (summary?.state == 'publicada' &&
                          summary?.mine?.productActive == false)
                        const Text(
                          'Este producto ya no está disponible para editar tu reseña.',
                        )
                      else if (summary?.state == null)
                        const Text(
                          'Las reseñas no están disponibles para este producto.',
                        ),
                    if (_canEdit) ...[
                      const Text('¿Qué te pareció este producto?'),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (var index = 1; index <= 5; index++)
                            IconButton(
                              tooltip:
                                  '$index ${index == 1 ? 'estrella' : 'estrellas'}',
                              isSelected: _rating == index,
                              onPressed: busy
                                  ? null
                                  : () => setState(() {
                                      _rating = index;
                                      _ratingError = null;
                                    }),
                              icon: RatingStar(
                                size: 28,
                                fill: index <= _rating ? 1 : 0,
                              ),
                            ),
                        ],
                      ),
                      if (_ratingError != null)
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            _ratingError!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      const SizedBox(height: 24),
                      TextFormField(
                        key: const Key('review-comment'),
                        controller: _comment,
                        focusNode: _commentFocus,
                        enabled: !busy,
                        maxLength: 1000,
                        minLines: 4,
                        maxLines: 8,
                        forceErrorText: _commentError,
                        decoration: accountInput(context, 'Escribe tu reseña')
                            .copyWith(
                              helperText: 'De $minimum a 1000 caracteres.',
                            ),
                        onChanged: (_) {
                          if (_commentError != null) {
                            setState(() => _commentError = null);
                          }
                        },
                        validator: (value) {
                          final length = value?.trim().length ?? 0;
                          if (length < minimum) {
                            return 'Escribe al menos $minimum caracteres.';
                          }
                          if (length > 1000) {
                            return 'Escribe como máximo 1000 caracteres.';
                          }
                          return null;
                        },
                      ),
                      if (_localError != null) ...[
                        const SizedBox(height: 12),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            _localError!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      FilledButton(
                        key: const Key('save-review'),
                        onPressed: busy ? null : _save,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 52),
                          shape: const StadiumBorder(),
                        ),
                        child: Text(busy ? 'Guardando…' : 'Guardar reseña'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
