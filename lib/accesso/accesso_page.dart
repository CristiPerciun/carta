import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/icone.dart';
import '../comune/parti.dart';
import '../comune/tema.dart';
import 'sessione.dart';

/// Si entra con l'account di Casa. Quando va bene non fa altro: è la porta dell'app (app.dart) che riporta
/// dove si stava andando.
class AccessoPage extends ConsumerStatefulWidget {
  const AccessoPage({super.key});

  @override
  ConsumerState<AccessoPage> createState() => _AccessoPageState();
}

class _AccessoPageState extends ConsumerState<AccessoPage> {
  final _email = TextEditingController(), _password = TextEditingController();
  final _suPassword = FocusNode();
  bool _mostra = false, _entro = false;
  String? _errore;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _suPassword.dispose();
    super.dispose();
  }

  Future<void> _entra() async {
    if (_entro) return;
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _errore = "Servono l'email e la password.");
      return;
    }
    setState(() {
      _entro = true;
      _errore = null;
    });
    try {
      await ref.read(sessioneProvider.notifier).entra(_email.text, _password.text);
      // Solo adesso: il browser propone di ricordare la password, e deve essere quella giusta
      TextInput.finishAutofillContext();
    } catch (e) {
      if (mounted) setState(() => _errore = fraseErrore(e));
    } finally {
      if (mounted) setState(() => _entro = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, c) => SingleChildScrollView(
          // Un po' sopra il centro quando c'è posto, in cima quando arriva la tastiera
          padding: EdgeInsets.fromLTRB(20, ((c.maxHeight - 460) * .38).clamp(24, 220).toDouble(), 20, 24),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: AutofillGroup(
                // Il browser ricorda la password quando lo diciamo noi, non se si cambia pagina a metà
                onDisposeAction: AutofillContextAction.cancel,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(header: true, child: Text('Quaderno', style: Stile.titolo(28))),
                    const SizedBox(height: 4),
                    Text("Entra con l'account di Casa.", style: Stile.testo(14, colore: Sistem.tenue)),
                    const SizedBox(height: 28),
                    _Campo(
                      etichetta: 'Email',
                      campo: TextField(
                        controller: _email,
                        autofocus: true,
                        style: Stile.testo(16),
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autocorrect: false,
                        enableSuggestions: false,
                        autofillHints: const [AutofillHints.username, AutofillHints.email],
                        onSubmitted: (_) => _suPassword.requestFocus(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _Campo(
                      etichetta: 'Password',
                      campo: TextField(
                        controller: _password,
                        focusNode: _suPassword,
                        obscureText: !_mostra,
                        style: Stile.testo(16),
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _entra(),
                        decoration: InputDecoration(
                          suffixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                          suffixIcon: PulsanteIcona(
                            _mostra ? Icone.nascondi : Icone.mostra,
                            etichetta: _mostra ? 'Nascondi la password' : 'Mostra la password',
                            onTap: () => setState(() => _mostra = !_mostra),
                          ),
                        ),
                      ),
                    ),
                    if (_errore != null) ...[
                      const SizedBox(height: 16),
                      Semantics(
                        liveRegion: true,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Padding(
                              padding: EdgeInsets.only(top: 1),
                              child: Icona(Icone.attenzione, lato: 18, colore: Sistem.forte),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(_errore!, style: Stile.testo(14, colore: Sistem.forte)),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Pulsante(_entro ? 'Entro…' : 'Entra', alto: 56, onTap: _entro ? null : _entra),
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

class _Campo extends StatelessWidget {
  const _Campo({required this.etichetta, required this.campo});

  final String etichetta;
  final Widget campo;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    label: etichetta,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Text(
            etichetta,
            style: Stile.testo(13, colore: Sistem.forte, peso: FontWeight.w500),
          ),
        ),
        const SizedBox(height: 6),
        campo,
      ],
    ),
  );
}
