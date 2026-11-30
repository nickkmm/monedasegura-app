import 'package:flutter/widgets.dart';

import '../../app/app_scope.dart';
import '../../data/domain_error.dart';
import '../../data/models/models.dart';
import '../../app/routes.dart';
import 'login_page.dart';

/// The simulated sign-in: owns the typed credentials and the error message.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  String? _error;
  bool _loading = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_loading) return;
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Escribe tu correo y tu contraseña.');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    final AppUser? user;
    try {
      user = await AppScope.read(
        context,
      ).signInAsync(_email.text, _password.text);
    } on DomainError {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'No se pudo conectar con el servidor. Intenta de nuevo.';
      });
      return;
    }
    if (!mounted) return;
    setState(() => _loading = false);
    if (user == null) {
      setState(() => _error = 'Correo o contraseña incorrectos.');
      return;
    }
    Navigator.of(context).pushReplacementNamed(firstAllowedRoute(user));
  }

  @override
  Widget build(BuildContext context) {
    return LoginPage(
      emailController: _email,
      passwordController: _password,
      error: _error,
      loading: _loading,
      onSubmit: _submit,
    );
  }
}
