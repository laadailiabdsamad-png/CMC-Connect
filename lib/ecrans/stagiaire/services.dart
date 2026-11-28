import 'package:material_ui/material_ui.dart';

import '../../etat/session.dart';
import '../../modeles/demandes.dart';
import '../../theme/cmc_theme.dart';
import '../../theme/dates_fr.dart';
import '../../widgets/pastille.dart';
import '../../widgets/surfaces.dart';

/// État d'une demande, en toutes lettres et en couleur.
Pastille pastilleDemande(BuildContext context, EtatDemande etat) {
  final c = context.cmc;
  final schema = Theme.of(context).colorScheme;
  return switch (etat) {
    EtatDemande.recue => Pastille(
      texte: etat.libelle,
      fond: c.surface,
      encre: schema.onSurface,
      bord: c.texteDoux,
    ),
    EtatDemande.enTraitement => Pastille(
      texte: etat.libelle,
      fond: c.attenteFond,
      encre: c.attenteTexte,
    ),
    EtatDemande.prete => Pastille(
      texte: etat.libelle,
      fond: c.alerteFond,
      encre: c.alerteTexte,
    ),
  };
}

Future<void> ouvrirSuivi(BuildContext context, Session session, String id) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SuiviDemande(session: session, demandeId: id),
      ),
    );

/// Carte « Ma demande » de l'accueil.
class CarteMaDemande extends StatelessWidget {
  const CarteMaDemande({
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
      onTap: () => ouvrirSuivi(context, session, demande.id),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'MA DEMANDE',
              style: texte.labelLarge?.copyWith(
                color: doux,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(demande.type.libelle, style: texte.titleMedium),
            if (demande.lieuRetrait case final lieu?)
              Text(
                'À retirer : $lieu',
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

/// Onglet « Services » du stagiaire.
class Services extends StatelessWidget {
  const Services({super.key, required this.session});

  final Session session;

  @override
  Widget build(BuildContext context) {
    final texte = Theme.of(context).textTheme;
    final doux = context.cmc.texteDoux;
    final marges = MediaQuery.paddingOf(context);
    final demande = session.maDemande(TypeDocument.attestationScolarite);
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
          Text('Services', style: texte.headlineMedium),
          const SizedBox(height: 4),
          Text(
            'Demandes de documents à la scolarité',
            style: texte.titleMedium?.copyWith(
              color: doux,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 20),
          SurfaceCmc(
            onTap: () => demande == null
                ? Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => DemandeAttestation(session: session),
                    ),
                  )
                : ouvrirSuivi(context, session, demande.id),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Attestation de scolarité', style: texte.titleMedium),
                  Text(
                    'Document papier, à retirer à la scolarité.',
                    style: texte.bodyMedium?.copyWith(color: doux),
                  ),
                  const SizedBox(height: 10),
                  if (demande != null) ...[
                    pastilleDemande(context, demande.etat),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: () =>
                          ouvrirSuivi(context, session, demande.id),
                      child: const Text('Voir ma demande'),
                    ),
                  ] else
                    FilledButton(
                      onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => DemandeAttestation(session: session),
                        ),
                      ),
                      child: const Text('Demander'),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Récapitulatif avant envoi : les informations viennent du compte connecté.
class DemandeAttestation extends StatefulWidget {
  const DemandeAttestation({super.key, required this.session});

  final Session session;

  @override
  State<DemandeAttestation> createState() => _DemandeAttestationState();
}

class _DemandeAttestationState extends State<DemandeAttestation> {
  bool _envoi = false;
  bool _echec = false;

  Future<void> _envoyer() async {
    // Bloque le bouton avant toute attente : un second appui ne fait rien.
    if (_envoi) return;
    setState(() {
      _envoi = true;
      _echec = false;
    });
    final session = widget.session;
    final navigateur = Navigator.of(context);
    try {
      final demande = await session.demandes.demander(
        session.stagiaire!,
        TypeDocument.attestationScolarite,
      );
      await session.rafraichir();
      if (!mounted) return;
      navigateur.pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => SuiviDemande(session: session, demandeId: demande.id),
        ),
      );
    } on Object {
      if (mounted) {
        setState(() {
          _envoi = false;
          _echec = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    final texte = Theme.of(context).textTheme;
    final doux = context.cmc.texteDoux;
    final schema = Theme.of(context).colorScheme;
    final stagiaire = session.stagiaire!;
    final enCours = session.maDemande(TypeDocument.attestationScolarite);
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

    return FondCmc(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Attestation de scolarité')),
        bottomNavigationBar: SafeArea(
          minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: enCours != null
              ? FilledButton(
                  onPressed: () => Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          SuiviDemande(session: session, demandeId: enCours.id),
                    ),
                  ),
                  child: const Text('Voir ma demande'),
                )
              : FilledButton(
                  onPressed: _envoi ? null : _envoyer,
                  child: Text(
                    _envoi
                        ? 'Envoi…'
                        : _echec
                        ? 'Réessayer'
                        : 'Envoyer la demande',
                  ),
                ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            Text(
              enCours != null
                  ? 'Vous avez déjà une demande en cours pour ce document.'
                  : 'Vérifiez les informations qui figureront sur '
                        'l’attestation, puis envoyez la demande à la '
                        'scolarité.',
              style: texte.bodyLarge,
            ),
            const SizedBox(height: 16),
            SurfaceCmc(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ligne('Nom', stagiaire.prenom),
                    ligne('Filière', stagiaire.filiere),
                    ligne('Année', stagiaire.annee),
                    ligne('Groupe', stagiaire.groupe),
                  ],
                ),
              ),
            ),
            if (_echec) ...[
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
                      'La demande n’a pas pu être enregistrée. Rien n’a été '
                      'envoyé : réessayez.',
                      style: texte.bodyLarge?.copyWith(
                        color: schema.onErrorContainer,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Suivi d'une demande : état, lieu de retrait et historique daté.
class SuiviDemande extends StatelessWidget {
  const SuiviDemande({
    super.key,
    required this.session,
    required this.demandeId,
  });

  final Session session;
  final String demandeId;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (context, _) {
      final texte = Theme.of(context).textTheme;
      final doux = context.cmc.texteDoux;
      final demande = session.listeDemandes
          .where((d) => d.id == demandeId)
          .firstOrNull;
      return FondCmc(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(title: const Text('Ma demande')),
          body: demande == null
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('Cette demande n’est plus disponible.'),
                )
              : RefreshIndicator(
                  onRefresh: session.rafraichir,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    children: [
                      Text(demande.type.libelle, style: texte.headlineSmall),
                      Text(
                        'Déposée le ${dateHeureFr(demande.deposeLe)}',
                        style: texte.bodyMedium?.copyWith(color: doux),
                      ),
                      const SizedBox(height: 12),
                      pastilleDemande(context, demande.etat),
                      const SizedBox(height: 16),
                      SurfaceCmc(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(switch (demande.etat) {
                            EtatDemande.recue =>
                              'La scolarité a bien reçu votre demande.',
                            EtatDemande.enTraitement =>
                              'La scolarité prépare votre attestation.',
                            EtatDemande.prete =>
                              'Votre attestation est prête. À retirer : '
                                  '${demande.lieuRetrait}.',
                          }, style: texte.titleMedium),
                        ),
                      ),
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
        ),
      );
    },
  );
}

/// Étapes datées, de la plus ancienne à la plus récente.
class HistoriqueDemande extends StatelessWidget {
  const HistoriqueDemande({super.key, required this.demande});

  final Demande demande;

  @override
  Widget build(BuildContext context) {
    final texte = Theme.of(context).textTheme;
    final doux = context.cmc.texteDoux;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final etape in demande.historique)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.check_circle,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(etape.etat.libelle, style: texte.titleMedium),
                      Text(
                        [
                          'Le ${dateHeureFr(etape.le)}',
                          ?etape.lieu,
                        ].join(' · '),
                        style: texte.bodyMedium?.copyWith(color: doux),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
