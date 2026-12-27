import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../comune/icone.dart';
import '../comune/parti.dart';
import '../comune/rete.dart';
import '../comune/tema.dart';
import 'password_salvata.dart';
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
  final _suEmail = FocusNode(), _suPassword = FocusNode();
  bool _mostra = false, _entro = false;
  String? _errore;

  /// La casella «Salva la password», e quella salvata qui l'altra volta, se c'è.
  bool _salva = false;
  Credenziali? _salvata;

  late final _ricordo = ref.read(passwordSalvataProvider);

  /// Vero se entrando si usa quella salvata: finché non se ne scrive un'altra, e l'account è quello.
  bool get _usaSalvata =>
      _password.text.isEmpty && _salvata != null && _email.text.trim().toLowerCase() == _salvata!.email.toLowerCase();

  @override
  void initState() {
    super.initState();
    _ritrova();
  }

  Future<void> _ritrova() async {
    final salvata = await _ricordo.leggi();
    if (!mounted) return;
    // Senza niente di salvato si comincia a scrivere; se no basta toccare «Entra», e la tastiera darebbe solo fastidio
    if (salvata == null) return _suEmail.requestFocus();
    setState(() {
      _salvata = salvata;
      _salva = true;
      if (_email.text.isEmpty) _email.text = salvata.email;
    });
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _suEmail.dispose();
    _suPassword.dispose();
    super.dispose();
  }

  /// Togliendo la spunta quella salvata sparisce subito, senza dover entrare.
  void _spunta() {
    setState(() {
      _salva = !_salva;
      if (!_salva && _salvata != null) {
        _salvata = null;
        _ricordo.dimentica().ignore();
      }
    });
  }

  Future<void> _entra() async {
    if (_entro) return;
    final email = _email.text.trim(), usaSalvata = _usaSalvata, salva = _salva;
    final password = usaSalvata ? _salvata!.password : _password.text;
    if (email.isEmpty || password.isEmpty) {
      setState(() => _errore = "Servono l'email e la password.");
      return;
    }
    setState(() {
      _entro = true;
      _errore = null;
    });
    final messaggero = ScaffoldMessenger.of(context);
    try {
      await ref.read(sessioneProvider.notifier).entra(email, password);
      // Solo adesso: anche il browser propone di ricordare la password, e deve essere quella giusta
      TextInput.finishAutofillContext(shouldSave: !usaSalvata);
      try {
        await (salva ? _ricordo.salva(email, password) : _ricordo.dimentica());
      } catch (_) {
        if (salva) avvisa(messaggero, 'Non sono riuscito a salvare la password su questo dispositivo');
      }
    } catch (e) {
      if (!mounted) return;
      final cambiata = usaSalvata && e is ErroreRete && e.tipo == TipoErrore.sessione;
      setState(() {
        _errore = cambiata ? 'La password salvata non è più quella giusta: scrivi quella nuova.' : fraseErrore(e);
        if (cambiata) _salvata = null;
      });
      if (cambiata) {
        _ricordo.dimentica().ignore();
        _suPassword.requestFocus();
      }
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
                    Semantics(header: true, child: Text('Carta', style: Stile.titolo(28))),
                    const SizedBox(height: 4),
                    Text("Entra con l'account di Casa.", style: Stile.testo(14, colore: Sistem.tenue)),
                    const SizedBox(height: 28),
                    _Campo(
                      etichetta: 'Email',
                      campo: TextField(
                        controller: _email,
                        focusNode: _suEmail,
                        onChanged: _salvata == null ? null : (_) => setState(() {}),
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
                        onChanged: _salvata == null ? null : (_) => setState(() {}),
                        obscureText: !_mostra,
                        style: Stile.testo(16),
                        textInputAction: TextInputAction.done,
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _entra(),
                        decoration: InputDecoration(
                          hintText: _usaSalvata ? 'Quella salvata' : null,
                          suffixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                          // Quella salvata si può usare, non leggere: il telefono può averlo in mano un altro
                          suffixIcon: _usaSalvata
                              ? null
                              : PulsanteIcona(
                                  _mostra ? Icone.nascondi : Icone.mostra,
                                  etichetta: _mostra ? 'Nascondi la password' : 'Mostra la password',
                                  onTap: () => setState(() => _mostra = !_mostra),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Semantics(
                      container: true,
                      checked: _salva,
                      label: 'Salva la password su questo dispositivo',
                      excludeSemantics: true,
                      onTap: _spunta,
                      child: InkWell(
                        onTap: _spunta,
                        borderRadius: BorderRadius.circular(6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          child: Row(
                            children: [
                              Casella(piena: _salva),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Salva la password su questo dispositivo',
                                  style: Stile.testo(14, colore: Sistem.forte),
                                ),
                              ),
                            ],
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
