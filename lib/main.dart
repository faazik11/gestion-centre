import 'dart:async';

import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'screens/accueil.dart';
import 'screens/connexion.dart';
import 'services/api.dart';
import 'services/mise_a_jour.dart';
import 'widgets/commun.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('fr_FR');
  MiseAJour.nettoyer();
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
  runApp(const AppliCentre());
}

class AppliCentre extends StatelessWidget {
  const AppliCentre({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Gestion Centre de Loisirs',
        debugShowCheckedModeBanner: false,
        scrollBehavior: const _DefilementSouris(),
        theme: themeCentre(),
        locale: const Locale('fr', 'FR'),
        supportedLocales: const [Locale('fr', 'FR')],
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: const Portail(),
      );
}

/// Affiche la connexion ou le logiciel selon l'état de la session.
class Portail extends StatefulWidget {
  const Portail({super.key});
  @override
  State<Portail> createState() => _PortailState();
}

class _PortailState extends State<Portail> {
  StreamSubscription<AuthState>? _abo;
  bool _chargement = true;
  String? _role;
  String? _message;

  @override
  void initState() {
    super.initState();
    _verifier();
    _abo = Supabase.instance.client.auth.onAuthStateChange.listen((e) {
      if (e.event == AuthChangeEvent.signedIn || e.event == AuthChangeEvent.signedOut) _verifier();
    });
  }

  @override
  void dispose() {
    _abo?.cancel();
    super.dispose();
  }

  Future<void> _verifier() async {
    if (Api.utilisateur == null) {
      setState(() { _chargement = false; _role = null; });
      return;
    }
    setState(() => _chargement = true);
    try {
      final r = await Api.monRole();
      if (r == null) {
        await Api.deconnexion();
        setState(() { _role = null; _message = "Ce compte n'a pas accès au logiciel du centre. Demande à l'administrateur de t'ajouter à l'équipe."; });
      } else {
        setState(() { _role = r; _message = null; });
      }
    } catch (e) {
      setState(() => _message = messageErreur(e));
    } finally {
      if (mounted) setState(() => _chargement = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_chargement) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_role == null || Api.utilisateur == null) return EcranConnexion(message: _message);
    return Accueil(role: _role!);
  }
}

/// Permet de faire défiler à la souris (cliquer-glisser) les rangées horizontales sur ordinateur.
class _DefilementSouris extends MaterialScrollBehavior {
  const _DefilementSouris();
  @override
  Set<PointerDeviceKind> get dragDevices => {...super.dragDevices, PointerDeviceKind.mouse, PointerDeviceKind.trackpad};
}
