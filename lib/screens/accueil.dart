import 'package:flutter/material.dart';

import '../models.dart';
import '../services/api.dart';
import '../services/donnees.dart';
import '../services/mise_a_jour.dart';
import '../widgets/commun.dart';
import 'appel.dart';
import 'contacts.dart';
import 'equipe.dart';
import 'groupes.dart';
import 'inscriptions.dart';
import 'paiements.dart';
import 'planning.dart';
import 'sessions.dart';

class _Section {
  final String titre;
  final IconData icone;
  final IconData iconeActive;
  final Widget Function(Donnees) ecran;
  const _Section(this.titre, this.icone, this.iconeActive, this.ecran);
}

class Accueil extends StatefulWidget {
  final String role;
  const Accueil({super.key, required this.role});
  @override
  State<Accueil> createState() => _AccueilState();
}

class _AccueilState extends State<Accueil> {
  late final Donnees _d = Donnees(widget.role);
  int _index = 0;

  /// Responsables : tout. Animateurs : ce qui sert pendant le centre.
  List<_Section> get _sections => [
        if (_d.estAdmin) _Section('Inscriptions', Icons.assignment_outlined, Icons.assignment, (d) => EcranInscriptions(donnees: d)),
        _Section('Appel', Icons.how_to_reg_outlined, Icons.how_to_reg, (d) => EcranAppel(donnees: d)),
        _Section('Planning', Icons.calendar_month_outlined, Icons.calendar_month, (d) => EcranPlanning(donnees: d)),
        _Section('Groupes', Icons.diversity_3_outlined, Icons.diversity_3, (d) => EcranGroupes(donnees: d)),
        if (_d.estAdmin) _Section('Paiements', Icons.euro_outlined, Icons.euro, (d) => EcranPaiements(donnees: d)),
        if (_d.estAdmin) _Section('Parents', Icons.mail_outline, Icons.mail, (d) => EcranContacts(donnees: d)),
        if (_d.estAdmin) _Section('Équipe', Icons.groups_outlined, Icons.groups, (d) => EcranEquipe(donnees: d)),
        if (_d.estAdmin) _Section('Réglages', Icons.settings_outlined, Icons.settings, (d) => EcranSessions(donnees: d)),
      ];

  InfoMiseAJour? _maj;

  @override
  void initState() {
    super.initState();
    _d.charger();
    _verifierMaj();
  }

  Future<void> _verifierMaj({bool manuel = false}) async {
    if (!MiseAJour.disponible) {
      if (manuel) afficherMessage(context, 'La version web est toujours à jour : recharge simplement la page.');
      return;
    }
    final m = await MiseAJour.verifier();
    if (!mounted) return;
    setState(() => _maj = m);
    if (manuel && m == null) afficherMessage(context, 'Le logiciel est à jour (version ${MiseAJour.numeroActuel}).');
  }

  Future<void> _installerMaj() async {
    final m = _maj;
    if (m == null) return;
    final android = MiseAJour.plateforme == 'android';
    final ok = await confirmer(
      context,
      'Mise à jour disponible',
      'Version ${m.numero} du ${dateHeure(m.date)} (tu as la version ${MiseAJour.numeroActuel}).\n\n'
          '${android ? 'Le fichier d\'installation va se télécharger : ouvre-le ensuite pour installer la mise à jour.' : 'Le logiciel va télécharger la mise à jour, se fermer puis se relancer tout seul.'}',
      bouton: 'Mettre à jour',
    );
    if (!ok || !mounted) return;
    final progression = ValueNotifier<double>(0);
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text('Mise à jour en cours…'),
        content: ValueListenableBuilder<double>(
          valueListenable: progression,
          builder: (_, v, __) => Column(mainAxisSize: MainAxisSize.min, children: [
            LinearProgressIndicator(value: v > 0 ? v : null),
            const SizedBox(height: 10),
            Text(v > 0 ? 'Téléchargement : ${(v * 100).round()} %' : 'Préparation…'),
          ]),
        ),
      ),
    );
    try {
      await MiseAJour.installer(m, (v) => progression.value = v);
      if (mounted) Navigator.of(context).pop(); // Android : le navigateur prend le relais
    } catch (e) {
      if (!mounted) return;
      Navigator.of(context).pop();
      afficherErreur(context, e);
    }
  }

  @override
  void dispose() {
    _d.dispose();
    super.dispose();
  }

  Widget _choixSession() => ListenableBuilder(
        listenable: _d,
        builder: (context, _) {
          final noms = _d.nomsSessions;
          if (noms.isEmpty) return const SizedBox.shrink();
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String?>(
                value: _d.sessionChoisie,
                dropdownColor: Couleurs.encre,
                iconEnabledColor: Colors.white,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('Toutes les sessions')),
                  ...noms.map((n) => DropdownMenuItem<String?>(value: n, child: Text(n))),
                ],
                onChanged: _d.choisirSession,
              ),
            ),
          );
        },
      );

  /// Barre du bas sur téléphone : 4 onglets + « Plus » s'il y en a davantage.
  Widget _barreMobile(List<_Section> sections) {
    if (sections.length <= 5) {
      return NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [for (final s in sections) NavigationDestination(icon: Icon(s.icone), selectedIcon: Icon(s.iconeActive), label: s.titre)],
      );
    }
    const visibles = 4;
    final dansPlus = _index >= visibles;
    return NavigationBar(
      selectedIndex: dansPlus ? visibles : _index,
      onDestinationSelected: (i) async {
        if (i < visibles) return setState(() => _index = i);
        final choix = await showModalBottomSheet<int>(
          context: context,
          showDragHandle: true,
          builder: (c) => SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (var k = visibles; k < sections.length; k++)
                ListTile(
                  leading: Icon(sections[k].icone),
                  title: Text(sections[k].titre, style: const TextStyle(fontWeight: FontWeight.w700)),
                  selected: k == _index,
                  onTap: () => Navigator.pop(c, k),
                ),
            ]),
          ),
        );
        if (choix != null) setState(() => _index = choix);
      },
      destinations: [
        for (var k = 0; k < visibles; k++)
          NavigationDestination(icon: Icon(sections[k].icone), selectedIcon: Icon(sections[k].iconeActive), label: sections[k].titre),
        NavigationDestination(
          icon: const Icon(Icons.more_horiz),
          label: dansPlus ? sections[_index].titre : 'Plus',
        ),
      ],
    );
  }

  Future<void> _deconnexion() async {
    if (await confirmer(context, 'Déconnexion', 'Se déconnecter du logiciel ?', bouton: 'Se déconnecter')) {
      await Api.deconnexion();
    }
  }

  @override
  Widget build(BuildContext context) {
    final sections = _sections;
    if (_index >= sections.length) _index = 0;
    final large = MediaQuery.sizeOf(context).width >= 900;

    final contenu = ListenableBuilder(
      listenable: _d,
      builder: (context, _) {
        if (_d.chargement && _d.inscriptions.isEmpty) return const Center(child: CircularProgressIndicator());
        if (_d.erreur != null && _d.inscriptions.isEmpty) {
          return MessageCentre(
            icone: Icons.cloud_off,
            texte: 'Impossible de charger les données.\n${_d.erreur}',
            action: FilledButton(onPressed: _d.charger, child: const Text('Réessayer')),
          );
        }
        return sections[_index].ecran(_d);
      },
    );

    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          const Text('🎒 ', style: TextStyle(fontSize: 22)),
          Flexible(child: Text(large ? 'Centre de Loisirs' : sections[_index].titre, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w900))),
        ]),
        bottom: large
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(52),
                child: Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 10), child: Align(alignment: Alignment.centerLeft, child: _choixSession())),
              ),
        actions: [
          if (large) _choixSession(),
          if (_maj != null)
            IconButton(
              tooltip: 'Mise à jour disponible',
              onPressed: _installerMaj,
              icon: const Badge(backgroundColor: Couleurs.corail, smallSize: 9, child: Icon(Icons.system_update_alt, color: Couleurs.soleil)),
            ),
          IconButton(tooltip: 'Actualiser', icon: const Icon(Icons.refresh), onPressed: _d.charger),
          PopupMenuButton<String>(
            tooltip: 'Mon compte',
            icon: const Icon(Icons.account_circle),
            onSelected: (v) {
              if (v == 'sortir') _deconnexion();
              if (v == 'maj') _maj != null ? _installerMaj() : _verifierMaj(manuel: true);
            },
            itemBuilder: (_) => [
              PopupMenuItem(enabled: false, child: Text('${Api.utilisateur?.email ?? ''}\n${_d.estAdmin ? 'Responsable' : 'Animateur'}')),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 'maj',
                child: ListTile(
                  leading: Icon(_maj != null ? Icons.system_update_alt : Icons.update),
                  title: Text(_maj != null ? 'Installer la mise à jour' : 'Vérifier les mises à jour'),
                  subtitle: Text(MiseAJour.numeroActuel > 0 ? 'Version ${MiseAJour.numeroActuel}' : 'Version de développement'),
                ),
              ),
              const PopupMenuItem(value: 'sortir', child: ListTile(leading: Icon(Icons.logout), title: Text('Se déconnecter'))),
            ],
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: large
          ? Row(children: [
              NavigationRail(
                extended: MediaQuery.sizeOf(context).width >= 1200,
                selectedIndex: _index,
                onDestinationSelected: (i) => setState(() => _index = i),
                labelType: MediaQuery.sizeOf(context).width >= 1200 ? NavigationRailLabelType.none : NavigationRailLabelType.all,
                destinations: [
                  for (final s in sections)
                    NavigationRailDestination(icon: Icon(s.icone), selectedIcon: Icon(s.iconeActive), label: Text(s.titre)),
                ],
              ),
              const VerticalDivider(width: 1),
              Expanded(child: contenu),
            ])
          : contenu,
      bottomNavigationBar: large ? null : _barreMobile(sections),
    );
  }
}
