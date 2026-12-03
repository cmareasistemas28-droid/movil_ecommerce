import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/router/instant_page_route.dart';
import '../../../../shared/widgets/account_layout.dart';
import '../../../../shared/widgets/reference_circle_button.dart';
import '../../../../shared/widgets/shop_layout.dart';
import '../../domain/entities/registration_failure.dart';
import '../../domain/registration_validation.dart';
import '../providers/auth_scope.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key, this.recovery = false});
  final bool recovery;
  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController(), _password = TextEditingController();
  final _emailFocus = FocusNode(), _passwordFocus = FocusNode();
  Map<String, String> _errors = {};
  String? _message, _success;
  bool _hidden = true;
  Future<void> _submit() async {
    final auth = AuthScope.of(context);
    if (auth.busy) return;
    _errors = {};
    if (!_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _message = null;
      _success = null;
    });
    try {
      if (widget.recovery) {
        final message = await auth.recoverPassword(_email.text);
        if (mounted) setState(() => _success = message);
      } else {
        await auth.login(_email.text, _password.text);
        if (!mounted) return;
        TextInput.finishAutofillContext(shouldSave: true);
        Navigator.pop(context, true);
      }
    } on RegistrationFailure catch (error) {
      if (!mounted) return;
      setState(() {
        _message = error.message;
        _errors = error.fields;
      });
      _form.currentState!.validate();
      if (_errors.containsKey('usuario') || _errors.containsKey('email')) {
        _emailFocus.requestFocus();
      } else if (_errors.containsKey('password')) {
        _passwordFocus.requestFocus();
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'No se pudo completar la solicitud. Inténtalo de nuevo.',
        );
      }
    }
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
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
          title: Text(
            widget.recovery ? 'Recuperar contraseña' : 'Iniciar sesión',
          ),
          leading: BackButton(
            onPressed: auth.busy ? null : () => Navigator.pop(context),
            style: ReferenceCircleButton.styleOf(context),
          ),
        ),
        body: SafeArea(
          child: ShopWidth(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              child: AutofillGroup(
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        widget.recovery
                            ? '¿Olvidaste tu contraseña?'
                            : 'Bienvenido de nuevo',
                        style: theme.textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        widget.recovery
                            ? 'Te enviaremos un enlace para crear una contraseña nueva en la web de Ciber-Max.'
                            : 'Ingresa con tu correo y contraseña.',
                        style: theme.textTheme.bodyLarge,
                      ),
                      const SizedBox(height: 24),
                      if (_message != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: Semantics(
                            liveRegion: true,
                            child: Text(
                              _message!,
                              style: TextStyle(color: theme.colorScheme.error),
                            ),
                          ),
                        ),
                      if (_success != null) ...[
                        AccountCard(
                          child: Semantics(
                            liveRegion: true,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.mark_email_read_outlined,
                                  color: theme.colorScheme.primary,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  _success!,
                                  key: const Key('recovery-success'),
                                ),
                                const SizedBox(height: 12),
                                const Text(
                                  'Revisa tu correo, cambia tu contraseña y vuelve a iniciar sesión.',
                                ),
                              ],
                            ),
                          ),
                        ),
                        FilledButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('Volver a iniciar sesión'),
                        ),
                      ] else ...[
                        AccountCard(
                          child: Column(
                            children: [
                              TextFormField(
                                key: const Key('login-email'),
                                controller: _email,
                                focusNode: _emailFocus,
                                enabled: !auth.busy,
                                keyboardType: TextInputType.emailAddress,
                                autofillHints: const [AutofillHints.username],
                                autocorrect: false,
                                enableSuggestions: false,
                                textInputAction: widget.recovery
                                    ? TextInputAction.done
                                    : TextInputAction.next,
                                decoration:
                                    accountInput(
                                      context,
                                      'Correo electrónico',
                                    ).copyWith(
                                      prefixIcon: const Icon(
                                        Icons.mail_outline_rounded,
                                      ),
                                      errorMaxLines: 5,
                                    ),
                                validator: (v) =>
                                    _errors['usuario'] ??
                                    _errors['email'] ??
                                    RegistrationValidation.email(v),
                                onChanged: (_) => setState(() {
                                  _errors.remove('usuario');
                                  _errors.remove('email');
                                }),
                                onFieldSubmitted: (_) => widget.recovery
                                    ? _submit()
                                    : _passwordFocus.requestFocus(),
                              ),
                              if (!widget.recovery) ...[
                                const SizedBox(height: 16),
                                TextFormField(
                                  key: const Key('login-password'),
                                  controller: _password,
                                  focusNode: _passwordFocus,
                                  enabled: !auth.busy,
                                  obscureText: _hidden,
                                  autocorrect: false,
                                  enableSuggestions: false,
                                  autofillHints: const [AutofillHints.password],
                                  textInputAction: TextInputAction.done,
                                  decoration:
                                      accountInput(
                                        context,
                                        'Contraseña',
                                      ).copyWith(
                                        prefixIcon: const Icon(
                                          Icons.lock_outline_rounded,
                                        ),
                                        errorMaxLines: 5,
                                        suffixIcon: IconButton(
                                          tooltip: _hidden
                                              ? 'Mostrar contraseña'
                                              : 'Ocultar contraseña',
                                          onPressed: () => setState(
                                            () => _hidden = !_hidden,
                                          ),
                                          icon: Icon(
                                            _hidden
                                                ? Icons.visibility_outlined
                                                : Icons.visibility_off_outlined,
                                          ),
                                        ),
                                      ),
                                  validator: (v) =>
                                      _errors['password'] ??
                                      ((v == null || v.isEmpty)
                                          ? 'Ingresa tu contraseña.'
                                          : null),
                                  onChanged: (_) => setState(
                                    () => _errors.remove('password'),
                                  ),
                                  onFieldSubmitted: (_) => _submit(),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if (!widget.recovery)
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: auth.busy
                                  ? null
                                  : () => Navigator.push(
                                      context,
                                      InstantPageRoute<void>(
                                        builder: (_) => Theme(
                                          data: theme,
                                          child: const LoginPage(
                                            recovery: true,
                                          ),
                                        ),
                                      ),
                                    ),
                              child: const Text('Olvidé mi contraseña'),
                            ),
                          ),
                        const SizedBox(height: 12),
                        FilledButton(
                          key: const Key('login-submit'),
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
                                        ? 'Procesando…'
                                        : widget.recovery
                                        ? 'Enviar enlace'
                                        : 'Iniciar sesión',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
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
