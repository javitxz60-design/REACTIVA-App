import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/env.dart';
import '../config/theme.dart';
import '../data/repository.dart';
import '../logic/app_data.dart';
import 'shell.dart';

/// Envuelve todo el navegador: sin sesión autorizada no existe ninguna pantalla interna.
class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.child});
  final Widget child;
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  AppData? _data;
  StreamSubscription<AuthState>? _sub;
  bool _checking = true;
  String? _message;
  final _password = TextEditingController();

  @override
  void initState() {
    super.initState();
    if (!Env.isConfigured) {
      _checking = false;
      return;
    }
    _sub = Supabase.instance.client.auth.onAuthStateChange.listen((s) {
      if (s.event == AuthChangeEvent.signedOut && mounted) {
        _data?.dispose();
        setState(() => _data = null);
      }
    });
    _restore();
  }

  Future<void> _restore() async {
    await Future<void>.delayed(const Duration(milliseconds: 1200)); // splash
    if (Supabase.instance.client.auth.currentSession != null) {
      await _enter();
    }
    if (mounted) setState(() => _checking = false);
  }

  Future<void> _enter() async {
    final data = AppData();
    try {
      if (!await data.repo.isMember()) {
        await Supabase.instance.client.auth.signOut();
        _message = 'Esta cuenta no está autorizada. Revisa el paso 05 de la guía.';
        return;
      }
    } catch (e) {
      _message = friendlyError(e);
      return;
    }
    _data = data;
    _message = null;
    unawaited(data.start());
  }

  Future<void> _login() async {
    setState(() => _checking = true);
    try {
      await Supabase.instance.client.auth
          .signInWithPassword(email: Env.clinicEmail, password: _password.text);
      _password.clear();
      await _enter();
    } catch (e) {
      _message = friendlyError(e);
    }
    if (mounted) setState(() => _checking = false);
  }

  @override
  void dispose() {
    _sub?.cancel();
    _data?.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data != null && !_checking) return AppScope(data: data, child: widget.child);
    // El navegador queda fuera del árbol; este Overlay da soporte al campo de texto.
    return Overlay(initialEntries: [OverlayEntry(builder: (_) => _screen())], key: ValueKey('$_checking$_message'));
  }

  Widget _screen() => Scaffold(
        backgroundColor: Colors.white,
        body: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Image.asset('assets/images/logo.png', width: 220),
              const SizedBox(height: 24),
              if (!Env.isConfigured)
                const Text('Falta configurar Supabase. Compila la app con tu archivo env.json.',
                    textAlign: TextAlign.center)
              else if (_checking)
                const CircularProgressIndicator()
              else ...[
                TextField(
                  controller: _password,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Clave del consultorio'),
                  onSubmitted: (_) => _login(),
                ),
                const SizedBox(height: 12),
                SizedBox(
                    width: double.infinity,
                    child: FilledButton(onPressed: _login, child: const Text('Ingresar'))),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(_message!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.expense)),
                  ),
              ],
            ]),
          ),
        ),
      );
}

/// Ruta inicial del navegador (solo se construye con sesión).
class HomeRoot extends StatelessWidget {
  const HomeRoot({super.key});
  @override
  Widget build(BuildContext context) => const Shell();
}
