import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../shared/widgets/account_layout.dart';
import '../../../../shared/widgets/reference_circle_button.dart';
import '../../../../shared/widgets/shop_layout.dart';
import '../../domain/entities/registration_failure.dart';
import '../../domain/entities/registration_request.dart';
import '../../domain/entities/google_auth_result.dart';
import '../../domain/registration_validation.dart';
import '../providers/auth_scope.dart';

class RegistrationPage extends StatefulWidget {
  const RegistrationPage({super.key, this.googleRegistration});
  final GoogleRegistration? googleRegistration;
  @override
  State<RegistrationPage> createState() => _RegistrationPageState();
}

class _RegistrationPageState extends State<RegistrationPage> {
  bool get _google => widget.googleRegistration != null;
  @override
  void initState() {
    super.initState();
    final account = widget.googleRegistration;
    if (account != null) {
      _controllers['nombres']!.text = account.firstNames;
      _controllers['apellidos']!.text = account.lastNames;
      _controllers['email']!.text = account.email;
    }
  }

  static const _order = [
    'nombres',
    'apellidos',
    'tipo_documento',
    'numero_documento',
    'telefono',
    'email',
    'password',
    'password_confirmation',
  ];
  final _form = GlobalKey<FormState>();
  final _termsAnchor = GlobalKey();
  final _messageAnchor = GlobalKey();
  final _controllers = {
    for (final name in _order.where((key) => key != 'tipo_documento'))
      name: TextEditingController(),
  };
  final _focus = {for (final name in _order) name: FocusNode()};
  final _errors = <String, String>{};
  String _documentType = 'DNI';
  String? _message;
  bool _terms = false;
  bool _marketing = false;
  bool _hidePassword = true;
  bool _hideConfirmation = true;

  String? _validate(String field, String? value) =>
      _errors[field] ??
      switch (field) {
        'nombres' => RegistrationValidation.name(value, 'tus nombres'),
        'apellidos' => RegistrationValidation.name(value, 'tus apellidos'),
        'tipo_documento' =>
          ['DNI', 'CE', 'RUC'].contains(_documentType)
              ? null
              : 'Selecciona un tipo de documento.',
        'numero_documento' => RegistrationValidation.document(
          _documentType,
          value,
        ),
        'telefono' => RegistrationValidation.phone(value),
        'email' => RegistrationValidation.email(value),
        'password' => RegistrationValidation.password(value),
        'password_confirmation' =>
          value == null || value.isEmpty
              ? 'Confirma tu contraseña.'
              : value != _controllers['password']!.text
              ? 'Las contraseñas no coinciden.'
              : null,
        _ => null,
      };

  Future<void> _focusInvalid() async {
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    for (final field in _order.where(
      (field) => !_google || !field.startsWith('password'),
    )) {
      if (_validate(field, _controllers[field]?.text) != null) {
        final node = _focus[field]!;
        if (node.context != null) {
          await Scrollable.ensureVisible(node.context!, alignment: .2);
        }
        node.requestFocus();
        return;
      }
    }
    if (_termsAnchor.currentContext != null) {
      await Scrollable.ensureVisible(
        _termsAnchor.currentContext!,
        alignment: .5,
      );
    }
  }

  Future<void> _submit() async {
    final auth = AuthScope.of(context);
    if (auth.busy) return;
    if (!_form.currentState!.validate()) {
      await _focusInvalid();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _message = null);
    try {
      final request = RegistrationRequest(
        firstNames: _controllers['nombres']!.text,
        lastNames: _controllers['apellidos']!.text,
        documentType: _documentType,
        documentNumber: _controllers['numero_documento']!.text,
        email: _controllers['email']!.text,
        phone: _controllers['telefono']!.text,
        password: _controllers['password']!.text,
        confirmation: _controllers['password_confirmation']!.text,
        acceptsTerms: _terms,
        acceptsMarketing: _marketing,
      );
      if (_google) {
        await auth.completeGoogleRegistration(
          widget.googleRegistration!,
          request,
        );
      } else {
        await auth.register(request);
      }
      if (!mounted) return;
      TextInput.finishAutofillContext(shouldSave: true);
      if (auth.notice != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(auth.notice!)));
      }
      Navigator.of(context).pop(true);
    } on RegistrationFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _errors.addAll(error.fields);
        _message = error.message;
      });
      if (_google && error.fields.containsKey('registro_token')) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.fields['registro_token']!)),
        );
        Navigator.pop(context, false);
        return;
      }
      if (_errors.isNotEmpty) {
        _form.currentState!.validate();
        await _focusInvalid();
      } else {
        await _revealMessage();
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'No se pudo completar el registro. Inténtalo de nuevo.',
        );
        await _revealMessage();
      }
    }
  }

  Future<void> _revealMessage() async {
    await WidgetsBinding.instance.endOfFrame;
    if (mounted && _messageAnchor.currentContext != null) {
      await Scrollable.ensureVisible(
        _messageAnchor.currentContext!,
        alignment: .2,
      );
    }
  }

  Widget _field(
    String name,
    String label,
    IconData icon, {
    TextInputType? keyboard,
    Iterable<String>? hints,
    bool secret = false,
    int? maxLength,
  }) {
    final hidden = name == 'password' ? _hidePassword : _hideConfirmation;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: TextFormField(
        key: ValueKey('registration-$name'),
        controller: _controllers[name],
        readOnly: _google && name == 'email',
        focusNode: _focus[name],
        keyboardType: keyboard,
        textCapitalization: name == 'nombres' || name == 'apellidos'
            ? TextCapitalization.words
            : TextCapitalization.none,
        autofillHints: hints,
        obscureText: secret && hidden,
        autocorrect: !secret && keyboard != TextInputType.emailAddress,
        enableSuggestions: !secret && keyboard != TextInputType.emailAddress,
        textInputAction: name == 'password_confirmation'
            ? TextInputAction.done
            : TextInputAction.next,
        onFieldSubmitted: (_) {
          final index = _order.indexOf(name);
          if (index < _order.length - 1) {
            _focus[_order[index + 1]]!.requestFocus();
          }
        },
        maxLength: maxLength,
        inputFormatters: name == 'telefono'
            ? [FilteringTextInputFormatter.digitsOnly]
            : null,
        autovalidateMode: AutovalidateMode.onUserInteraction,
        validator: (value) => _validate(name, value),
        onChanged: (_) {
          if (_errors.containsKey(name)) setState(() => _errors.remove(name));
        },
        decoration: accountInput(context, label).copyWith(
          prefixIcon: Icon(icon, size: 20),
          errorMaxLines: 8,
          counterText: '',
          suffixIcon: !secret
              ? null
              : IconButton(
                  tooltip: hidden ? 'Mostrar $label' : 'Ocultar $label',
                  onPressed: () => setState(() {
                    if (name == 'password') {
                      _hidePassword = !hidden;
                    } else {
                      _hideConfirmation = !hidden;
                    }
                  }),
                  icon: Icon(
                    hidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                  ),
                ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    for (final node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = AuthScope.of(context);
    final theme = Theme.of(context);
    return PopScope(
      canPop: !auth.busy,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_google ? 'Completar registro' : 'Crear cuenta'),
          leading: BackButton(
            onPressed: auth.busy ? null : () => Navigator.pop(context),
            style: ReferenceCircleButton.styleOf(context),
          ),
        ),
        body: SafeArea(
          child: ShopWidth(
            child: SingleChildScrollView(
              key: const Key('registration-scroll'),
              padding: const EdgeInsets.all(20),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: AutofillGroup(
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Tu cuenta en Ciber-Max',
                        style: theme.textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Completa tus datos para empezar a comprar.',
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 20),
                      if (_message != null)
                        Padding(
                          key: _messageAnchor,
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              _message!,
                              key: const Key('registration-message'),
                              style: TextStyle(color: theme.colorScheme.error),
                            ),
                          ),
                        ),
                      AbsorbPointer(
                        absorbing: auth.busy,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AccountCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'Datos personales',
                                    style: theme.textTheme.titleLarge,
                                  ),
                                  _field(
                                    'nombres',
                                    'Nombres',
                                    Icons.person_outline_rounded,
                                    keyboard: TextInputType.name,
                                    hints: const [AutofillHints.givenName],
                                    maxLength: 100,
                                  ),
                                  _field(
                                    'apellidos',
                                    'Apellidos',
                                    Icons.people_outline_rounded,
                                    keyboard: TextInputType.name,
                                    hints: const [AutofillHints.familyName],
                                    maxLength: 100,
                                  ),
                                  const SizedBox(height: 16),
                                  DropdownButtonFormField<String>(
                                    key: const Key(
                                      'registration-tipo_documento',
                                    ),
                                    initialValue: _documentType,
                                    focusNode: _focus['tipo_documento'],
                                    isExpanded: true,
                                    decoration:
                                        accountInput(
                                          context,
                                          'Tipo de documento',
                                        ).copyWith(
                                          prefixIcon: const Icon(
                                            Icons.badge_outlined,
                                            size: 20,
                                          ),
                                        ),
                                    items: [
                                      for (final type in ['DNI', 'CE', 'RUC'])
                                        DropdownMenuItem(
                                          value: type,
                                          child: Text(type),
                                        ),
                                    ],
                                    validator: (value) =>
                                        _validate('tipo_documento', value),
                                    onChanged: (value) {
                                      if (value != null) {
                                        setState(() {
                                          _documentType = value;
                                          _controllers['numero_documento']!
                                              .clear();
                                          _errors.remove('tipo_documento');
                                          _errors.remove('numero_documento');
                                        });
                                      }
                                    },
                                  ),
                                  _field(
                                    'numero_documento',
                                    'Número de documento',
                                    Icons.numbers_rounded,
                                    keyboard: _documentType == 'CE'
                                        ? TextInputType.text
                                        : TextInputType.number,
                                    maxLength: _documentType == 'DNI'
                                        ? 8
                                        : _documentType == 'RUC'
                                        ? 11
                                        : 12,
                                  ),
                                ],
                              ),
                            ),
                            AccountCard(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text(
                                    'Contacto',
                                    style: theme.textTheme.titleLarge,
                                  ),
                                  _field(
                                    'telefono',
                                    'Celular',
                                    Icons.phone_outlined,
                                    keyboard: TextInputType.phone,
                                    hints: const [
                                      AutofillHints.telephoneNumberNational,
                                    ],
                                    maxLength: 9,
                                  ),
                                  _field(
                                    'email',
                                    'Correo electrónico',
                                    Icons.mail_outline_rounded,
                                    keyboard: TextInputType.emailAddress,
                                    hints: const [AutofillHints.email],
                                    maxLength: 255,
                                  ),
                                ],
                              ),
                            ),
                            if (!_google)
                              AccountCard(
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Text(
                                      'Contraseña',
                                      style: theme.textTheme.titleLarge,
                                    ),
                                    _field(
                                      'password',
                                      'Contraseña',
                                      Icons.lock_outline_rounded,
                                      hints: const [AutofillHints.newPassword],
                                      secret: true,
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      'Mínimo 8 caracteres: 2 mayúsculas, 2 minúsculas, 2 números y 2 símbolos. Sin espacios.',
                                      style: theme.textTheme.bodySmall,
                                    ),
                                    _field(
                                      'password_confirmation',
                                      'Confirmar contraseña',
                                      Icons.lock_outline_rounded,
                                      hints: const [AutofillHints.newPassword],
                                      secret: true,
                                    ),
                                  ],
                                ),
                              ),
                            FormField<bool>(
                              key: _termsAnchor,
                              initialValue: false,
                              validator: (_) =>
                                  _errors['acepta_terminos'] ??
                                  (_terms
                                      ? null
                                      : 'Acepta los Términos y Condiciones y la Política de Privacidad.'),
                              builder: (state) => Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  CheckboxListTile(
                                    key: const Key('registration-terms'),
                                    value: _terms,
                                    controlAffinity:
                                        ListTileControlAffinity.leading,
                                    contentPadding: EdgeInsets.zero,
                                    title: const Text(
                                      'Acepto los Términos y Condiciones y la Política de Privacidad.',
                                    ),
                                    onChanged: (value) {
                                      setState(() {
                                        _terms = value ?? false;
                                        _errors.remove('acepta_terminos');
                                      });
                                      state.didChange(_terms);
                                    },
                                  ),
                                  if (state.errorText != null)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                      child: Text(
                                        state.errorText!,
                                        style: TextStyle(
                                          color: theme.colorScheme.error,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            CheckboxListTile(
                              key: const Key('registration-marketing'),
                              value: _marketing,
                              controlAffinity: ListTileControlAffinity.leading,
                              contentPadding: EdgeInsets.zero,
                              title: const Text(
                                'Acepto recibir promociones y novedades (opcional).',
                              ),
                              onChanged: (value) =>
                                  setState(() => _marketing = value ?? false),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        key: const Key('registration-submit'),
                        onPressed: auth.busy ? null : _submit,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              if (auth.busy) ...[
                                const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                ),
                                const SizedBox(width: 12),
                              ],
                              Flexible(
                                child: Text(
                                  auth.busy
                                      ? 'Creando cuenta…'
                                      : 'Crear mi cuenta',
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
