import 'package:flutter/material.dart';

import '../models.dart';
import '../services/api.dart';
import '../services/donnees.dart';
import '../services/mise_a_jour.dart';
import '../widgets/commun.dart';
import 'appel.dart';
import 'comptabilite.dart';
import 'contacts.dart';
import 'equipe.dart';
import 'groupes.dart';
import 'inscriptions.dart';
import 'paiements.dart';
import 'planning.dart';
import 'sessions.dart';
import 'tableau_de_bord.dart';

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
        _Section('Tableau de bord', Icons.dashboard_outlined, Icons.dashboard, (d) => EcranTableauDeBord(donnees: d, allerA: _allerA)),
        if (_d.estAdmin) _Section('Inscriptions', Icons.assignment_outlined, Icons.assignment, (d) => EcranInscriptions(donnees: d)),
        _Section('Appel', Icons.how_to_reg_outlined, Icons.how_to_reg, (d) => EcranAppel(donnees: d)),
        _Section('Planning', Icons.calendar_month_outlined, Icons.calendar_month, (d) => EcranPlanning(donnees: d)),
        _Section('Groupes', Icons.diversity_3_outlined, Icons.diversity_3, (d) => EcranGroupes(donnees: d)),
        if (_d.estAdmin) _Section('Paiements', Icons.euro_outlined, Icons.euro, (d) => EcranPaiements(donnees: d)),
        if (_d.estAdmin) _Section('Comptabilité', Icons.account_balance_outlined, Icons.account_balance, (d) => EcranComptabilite(donnees: d)),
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
      showDialog(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('La mise à jour n\'a pas pu se faire'),
          content: SelectableText('${messageErreur(e)}\n\nTu peux télécharger la nouvelle version à la main sur GitHub (Releases).'),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
        ),
      );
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

  static String _court(String t) => t == 'Tableau de bord' ? 'Accueil' : t;

  /// Barre du bas sur téléphone : 4 onglets + « Plus » s'il y en a davantage.
  Widget _barreMobile(List<_Section> sections) {
    if (sections.length <= 5) {
      return NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [for (final s in sections) NavigationDestination(icon: Icon(s.icone), selectedIcon: Icon(s.iconeActive), label: _court(s.titre))],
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
          NavigationDestination(icon: Icon(sections[k].icone), selectedIcon: Icon(sections[k].iconeActive), label: _court(sections[k].titre)),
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

  void _allerA(String titre) {
    final k = _sections.indexWhere((x) => x.titre == titre);
    if (k >= 0) setState(() => _index = k);
  }

  Widget _contenu(List<_Section> sections) => ListenableBuilder(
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
          final ecran = sections[_index].ecran(_d);
          // Pages de type « liste » : largeur limitée sur grand écran pour rester lisibles
          const etroites = {'Paiements', 'Parents', 'Équipe', 'Réglages'};
          if (etroites.contains(sections[_index].titre) && MediaQuery.sizeOf(context).width >= 900) {
            return Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1000), child: ecran));
          }
          return ecran;
        },
      );

  PopupMenuButton<String> _menuCompte({Widget? enfant}) => PopupMenuButton<String>(
        tooltip: 'Mon compte',
        icon: enfant == null ? const Icon(Icons.account_circle) : null,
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
        child: enfant,
      );

  // ---------------------------------------------------------------- Ordinateur : tableau de bord
  Widget _barreLaterale(List<_Section> sections) {
    final moi = _d.membre(Api.utilisateur?.id ?? '');
    final nom = (moi?.nom ?? '').isNotEmpty ? moi!.nom : (Api.utilisateur?.email ?? '');
    return Container(
      width: 248,
      color: Couleurs.encre,
      child: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
            child: Row(children: [
              ClipRRect(borderRadius: BorderRadius.circular(10), child: Container(width: 40, height: 40, color: Couleurs.soleil, alignment: Alignment.center, child: const Text('☀️', style: TextStyle(fontSize: 22)))),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Centre de Loisirs', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                  Text('Espace équipe', style: TextStyle(color: Colors.white60, fontWeight: FontWeight.w600, fontSize: 12)),
                ]),
              ),
            ]),
          ),
          Expanded(
            child: ListView(padding: const EdgeInsets.symmetric(horizontal: 12), children: [
              for (var k = 0; k < sections.length; k++) ...[
                if (k > 0 && sections[k].titre == 'Paiements')
                  const Padding(
                    padding: EdgeInsets.fromLTRB(12, 18, 12, 6),
                    child: Text('GESTION', style: TextStyle(color: Colors.white38, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1)),
                  ),
                _EntreeMenu(section: sections[k], actif: k == _index, onTap: () => setState(() => _index = k)),
              ],
            ]),
          ),
          if (_maj != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Material(
                color: Couleurs.soleil,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _installerMaj,
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Row(children: [
                      Icon(Icons.system_update_alt, color: Couleurs.encre),
                      SizedBox(width: 10),
                      Expanded(child: Text('Mise à jour disponible', style: TextStyle(fontWeight: FontWeight.w900, color: Couleurs.encre))),
                    ]),
                  ),
                ),
              ),
            ),
          const Divider(color: Colors.white12, height: 1),
          _menuCompte(
            enfant: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: Colors.white12,
                  child: Text(nom.isEmpty ? '?' : nom[0].toUpperCase(), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(nom, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800), overflow: TextOverflow.ellipsis),
                    Text('${_d.estAdmin ? 'Responsable' : 'Animateur'}${MiseAJour.numeroActuel > 0 ? ' · v${MiseAJour.numeroActuel}' : ''}',
                        style: const TextStyle(color: Colors.white60, fontSize: 12)),
                  ]),
                ),
                const Icon(Icons.unfold_more, color: Colors.white54, size: 18),
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _barreHaut(_Section section) => Container(
        height: 68,
        padding: const EdgeInsets.symmetric(horizontal: 28),
        decoration: const BoxDecoration(color: Colors.white, border: Border(bottom: BorderSide(color: Couleurs.ligne))),
        child: Row(children: [
          Icon(section.iconeActive, color: Couleurs.encre),
          const SizedBox(width: 12),
          Text(section.titre, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Couleurs.encre)),
          const Spacer(),
          ListenableBuilder(
            listenable: _d,
            builder: (context, _) {
              final noms = _d.nomsSessions;
              if (noms.isEmpty) return const SizedBox.shrink();
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(color: Couleurs.fond, borderRadius: BorderRadius.circular(12), border: Border.all(color: Couleurs.ligne)),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String?>(
                    value: _d.sessionChoisie,
                    icon: const Icon(Icons.keyboard_arrow_down),
                    style: const TextStyle(color: Couleurs.encre, fontWeight: FontWeight.w800),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('📅  Toutes les sessions')),
                      ...noms.map((n) => DropdownMenuItem<String?>(value: n, child: Text('📅  $n'))),
                    ],
                    onChanged: _d.choisirSession,
                  ),
                ),
              );
            },
          ),
          const SizedBox(width: 8),
          IconButton(tooltip: 'Actualiser', icon: const Icon(Icons.refresh, color: Couleurs.encre), onPressed: _d.charger),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final sections = _sections;
    if (_index >= sections.length) _index = 0;
    final large = MediaQuery.sizeOf(context).width >= 900;

    if (large) {
      return Scaffold(
        backgroundColor: Couleurs.fond,
        body: Row(children: [
          _barreLaterale(sections),
          Expanded(
            child: Column(children: [
              _barreHaut(sections[_index]),
              Expanded(child: _contenu(sections)),
            ]),
          ),
        ]),
      );
    }

    // ---------------------------------------------------------------- Téléphone
    return Scaffold(
      appBar: AppBar(
        title: Row(children: [
          const Text('☀️ ', style: TextStyle(fontSize: 20)),
          Flexible(child: Text(sections[_index].titre, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900))),
        ]),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 10), child: Align(alignment: Alignment.centerLeft, child: _choixSession())),
        ),
        actions: [
          if (_maj != null)
            IconButton(
              tooltip: 'Mise à jour disponible',
              onPressed: _installerMaj,
              icon: const Badge(backgroundColor: Couleurs.corail, smallSize: 9, child: Icon(Icons.system_update_alt, color: Couleurs.soleil)),
            ),
          IconButton(tooltip: 'Actualiser', icon: const Icon(Icons.refresh), onPressed: _d.charger),
          _menuCompte(),
          const SizedBox(width: 6),
        ],
      ),
      body: _contenu(sections),
      bottomNavigationBar: _barreMobile(sections),
    );
  }
}

class _EntreeMenu extends StatelessWidget {
  final _Section section;
  final bool actif;
  final VoidCallback onTap;
  const _EntreeMenu({required this.section, required this.actif, required this.onTap});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 2),
        child: Material(
          color: actif ? Colors.white.withValues(alpha: .12) : Colors.transparent,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            hoverColor: Colors.white.withValues(alpha: .06),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(children: [
                Icon(actif ? section.iconeActive : section.icone, color: actif ? Couleurs.soleil : Colors.white70, size: 22),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(section.titre,
                      style: TextStyle(color: actif ? Colors.white : Colors.white70, fontWeight: actif ? FontWeight.w900 : FontWeight.w600, fontSize: 15)),
                ),
                if (actif) Container(width: 6, height: 6, decoration: const BoxDecoration(color: Couleurs.soleil, shape: BoxShape.circle)),
              ]),
            ),
          ),
        ),
      );
}
