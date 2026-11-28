import 'package:material_ui/material_ui.dart';

import '../../etat/session.dart';
import '../../modeles/demandes.dart';
import '../../theme/cmc_theme.dart';
import '../../theme/dates_fr.dart';
import '../../widgets/surfaces.dart';
import '../stagiaire/services.dart';

enum FiltreDemandes {
  aTraiter('À traiter'),
  recues('Reçues'),
  enTraitement('En traitement'),
  pretes('Prêtes'),
  toutes('Toutes');

  const FiltreDemandes(this.libelle);
  final String libelle;

  bool garde(Demande d) => switch (this) {
    aTraiter => d.etat != EtatDemande.prete,
    recues => d.etat == EtatDemande.recue,
    enTraitement => d.etat == EtatDemande.enTraitement,
    pretes => d.etat == EtatDemande.prete,
    toutes => true,
  };
}

/// Pour chercher « dev201 », « DEV 201 » ou « ines » indifféremment.
String _simplifier(String texte) {
  const accents = {
    'à': 'a', 'â': 'a', 'ä': 'a', 'ç': 'c', 'é': 'e', 'è': 'e', 'ê': 'e', //
    'ë': 'e', 'î': 'i', 'ï': 'i', 'ô': 'o', 'ö': 'o', 'ù': 'u', 'û': 'u',
    'ü': 'u',
  };
  final bas = texte.toLowerCase();
  final sortie = StringBuffer();
  for (final c in bas.split('')) {
    if (c.trim().isEmpty) continue;
    sortie.write(accents[c] ?? c);
  }
  return sortie.toString();
}

bool correspond(Demande d, String recherche) {
  final r = _simplifier(recherche);
  return r.isEmpty ||
      _simplifier(d.stagiaireNom).contains(r) ||
      _simplifier(d.groupe).contains(r);
}

/// Onglet « Demandes » du gestionnaire.
class ListeDemandes extends StatefulWidget {
  const ListeDemandes({super.key, required this.session});

  final Session session;

  @override
  State<ListeDemandes> createState() => _ListeDemandesState();
}

class _ListeDemandesState extends State<ListeDemandes> {
  final _recherche = TextEditingController();
  FiltreDemandes _filtre = FiltreDemandes.aTraiter;

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final texte = Theme.of(context).textTheme;
    final marges = MediaQuery.paddingOf(context);
    final visibles = [
      for (final d in session.listeDemandes)
        if (_filtre.garde(d) && correspond(d, _recherche.text)) d,
    ];
    return RefreshIndicator(
      onRefresh: session.rafraichir,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(
          16,
          marges.top + 16,
          16,
          marges.bottom + 16,
        ),
        children: [
          Text('Demandes', style: texte.headlineMedium),
          const SizedBox(height: 16),
          TextField(
            controller: _recherche,
            onChanged: (_) => setState(() {}),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              labelText: 'Rechercher un nom ou un groupe',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _recherche.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Effacer la recherche',
                      onPressed: () => setState(_recherche.clear),
                      icon: const Icon(Icons.close),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final f in FiltreDemandes.values)
                ChoiceChip(
                  label: Text(f.libelle),
                  selected: _filtre == f,
                  onSelected: (_) => setState(() => _filtre = f),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(switch (visibles.length) {
            0 => 'Aucune demande',
            1 => '1 demande',
            final n => '$n demandes',
          }, style: texte.titleMedium),
          const SizedBox(height: 8),
          if (visibles.isEmpty)
            Text(
              session.listeDemandes.isEmpty
                  ? 'Aucune demande reçue pour le moment.'
                  : 'Aucune demande ne correspond à cette recherche.',
              style: texte.bodyLarge,
            ),
          for (final d in visibles)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _LigneDemande(
                key: ValueKey('demande-${d.id}'),
                session: session,
                demande: d,
              ),
            ),
        ],
      ),
    );
  }
}

class _LigneDemande extends StatelessWidget {
  const _LigneDemande({
    super.key,
    required this.session,
    required this.demande,
  });

  final Session session;
  final Demande demande;

  @override
  Widget build(BuildContext context) {
    final texte = Theme.of(context).textTheme;
    final doux = context.cmc.texteDoux;
    return SurfaceCmc(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) =>
              DetailDemande(session: session, demandeId: demande.id),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(demande.type.libelle, style: texte.titleMedium),
            Text(
              '${demande.stagiaireNom} · Groupe ${demande.groupe}',
              style: texte.bodyLarge,
            ),
            Text(
              'Déposée le ${dateHeureFr(demande.deposeLe)}',
              style: texte.bodyMedium?.copyWith(color: doux),
            ),
            const SizedBox(height: 8),
            pastilleDemande(context, demande.etat),
          ],
        ),
      ),
    );
  }
}

/// Détail d'une demande et action de l'étape en cours.
class DetailDemande extends StatefulWidget {
  const DetailDemande({
    super.key,
    required this.session,
    required this.demandeId,
  });

  final Session session;
  final String demandeId;

  @override
  State<DetailDemande> createState() => _DetailDemandeState();
}

class _DetailDemandeState extends State<DetailDemande> {
  final _lieu = TextEditingController(text: 'Bureau de la scolarité');
  bool _enCours = false;
  String? _probleme;

  @override
  void dispose() {
    _lieu.dispose();
    super.dispose();
  }

  Future<void> _agir(
    Future<Demande> Function() action,
    String confirmation,
  ) async {
    final session = widget.session;
    final messager = ScaffoldMessenger.of(context);
    final avant = session.listeDemandes
        .where((d) => d.id == widget.demandeId)
        .firstOrNull;
    setState(() {
      _enCours = true;
      _probleme = null;
    });
    try {
      await action();
      await session.rafraichir();
      messager
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(confirmation),
          ),
        );
    } on DemandeRefusee catch (refus) {
      _probleme = refus.message;
      await session.rafraichir();
    } on Object {
      _probleme =
          'L’enregistrement a échoué. La demande reste « '
          '${avant?.etat.libelle ?? ''} » : réessayez.';
    }
    if (mounted) setState(() => _enCours = false);
  }

  Future<void> _marquerPrete(Demande demande) async {
    final lieu = _lieu.text.trim();
    if (lieu.isEmpty) {
      setState(() => _probleme = 'Indiquez le lieu de retrait.');
      return;
    }
    final confirme = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Marquer prête au retrait ?'),
        content: Text(
          '${demande.stagiaireNom} verra que son attestation est à retirer : '
          '$lieu.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirmer'),
          ),
        ],
      ),
    );
    if (confirme != true) return;
    final session = widget.session;
    await _agir(
      () => session.demandes.marquerPrete(
        session.gestionnaire!,
        demande.id,
        lieu,
      ),
      'Demande prête au retrait : $lieu.',
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.session,
    builder: (context, _) {
      final session = widget.session;
      final texte = Theme.of(context).textTheme;
      final doux = context.cmc.texteDoux;
      final schema = Theme.of(context).colorScheme;
      final demande = session.listeDemandes
          .where((d) => d.id == widget.demandeId)
          .firstOrNull;
      Widget ligne(String libelle, String valeur) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Semantics(
          label: '$libelle : $valeur',
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(libelle, style: texte.labelLarge?.copyWith(color: doux)),
              Text(valeur, style: texte.titleMedium),
            ],
          ),
        ),
      );

      final Widget? action = switch (demande?.etat) {
        EtatDemande.recue => FilledButton(
          onPressed: _enCours
              ? null
              : () => _agir(
                  () => session.demandes.commencerTraitement(
                    session.gestionnaire!,
                    demande!.id,
                  ),
                  'Traitement commencé.',
                ),
          child: Text(
            _enCours
                ? 'Enregistrement…'
                : _probleme == null
                ? 'Commencer le traitement'
                : 'Réessayer : commencer le traitement',
          ),
        ),
        EtatDemande.enTraitement => FilledButton(
          onPressed: _enCours ? null : () => _marquerPrete(demande!),
          child: Text(
            _enCours ? 'Enregistrement…' : 'Marquer prête au retrait',
          ),
        ),
        _ => null,
      };

      return FondCmc(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(title: const Text('Demande')),
          bottomNavigationBar: action == null
              ? null
              : SafeArea(
                  minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: action,
                ),
          body: demande == null
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Cette demande n’existe plus.'),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                  children: [
                    Text(demande.type.libelle, style: texte.headlineSmall),
                    const SizedBox(height: 8),
                    pastilleDemande(context, demande.etat),
                    const SizedBox(height: 16),
                    SurfaceCmc(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            ligne('Stagiaire', demande.stagiaireNom),
                            ligne('Filière', demande.filiere),
                            ligne('Année', demande.annee),
                            ligne('Groupe', demande.groupe),
                            ligne('Déposée le', dateHeureFr(demande.deposeLe)),
                          ],
                        ),
                      ),
                    ),
                    if (_probleme case final p?) ...[
                      const SizedBox(height: 16),
                      Semantics(
                        liveRegion: true,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: schema.errorContainer,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text(
                              p,
                              style: texte.bodyLarge?.copyWith(
                                color: schema.onErrorContainer,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (demande.etat == EtatDemande.enTraitement) ...[
                      const SizedBox(height: 16),
                      TextField(
                        controller: _lieu,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Lieu de retrait',
                        ),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Semantics(
                      header: true,
                      child: Text('Historique', style: texte.titleLarge),
                    ),
                    const SizedBox(height: 8),
                    HistoriqueDemande(demande: demande),
                  ],
                ),
        ),
      );
    },
  );
}
