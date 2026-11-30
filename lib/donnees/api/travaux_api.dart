import '../../modeles/compte.dart';
import '../../modeles/travaux.dart';
import '../travaux_repository.dart';
import 'client_api.dart';
import 'json_api.dart';

/// TP, supports et rendus stockés sur le serveur, fichiers compris. Le
/// formulaire est contrôlé ici avant l'envoi (pas d'envoi inutile de 20 Mo),
/// puis le serveur applique les mêmes règles et les droits.
class TravauxApi implements TravauxRepository {
  TravauxApi(this.client, {DateTime Function()? horloge})
    : _horloge = horloge ?? DateTime.now;

  final ClientApi client;
  final DateTime Function() _horloge;

  static Future<T> _traduire<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on RefusServeur catch (refus) {
      throw TravailRefuse([
        for (final p in refus.problemes)
          ProblemeTravail(p.message, ChampTravail.values.asNameMap()[p.champ]),
      ]);
    }
  }

  @override
  Future<List<TpSuivi>> tpsFormateur(Formateur formateur) async => [
    for (final j in liste(await client.lire('/api/tps')))
      TpSuivi(
        tp: Tp.depuisJson(objet(j['tp'])),
        rendus: liste(j['rendus']).map(Rendu.depuisJson).toList(),
      ),
  ];

  @override
  Future<List<TravailStagiaire>> travauxStagiaire(
    Stagiaire stagiaire,
  ) async => [
    for (final j in liste(await client.lire('/api/tps')))
      TravailStagiaire(
        tp: Tp.depuisJson(objet(j['tp'])),
        rendu: j['rendu'] == null ? null : Rendu.depuisJson(objet(j['rendu'])),
      ),
  ];

  @override
  Future<List<Support>> supportsFormateur(Formateur formateur) => _supports();

  @override
  Future<List<Support>> supportsStagiaire(Stagiaire stagiaire) => _supports();

  Future<List<Support>> _supports() async =>
      liste(await client.lire('/api/supports'))
          .map(Support.depuisJson)
          .toList();

  @override
  Future<Support> ajouterSupport(
    Formateur formateur, {
    required String seanceId,
    required String titre,
    required FichierChoisi? fichier,
  }) => _traduire(() async {
    final problemes = verifierSupport(titre: titre, fichier: fichier);
    if (problemes.isNotEmpty) throw TravailRefuse(problemes);
    final j = await client.envoyerFormulaire('/api/supports', {
      'seance': seanceId,
      'titre': titre.trim(),
    }, fichier: fichier);
    return Support.depuisJson(objet(j));
  });

  @override
  Future<Tp> publierTp(
    Formateur formateur, {
    required String seanceId,
    required String titre,
    required String consigne,
    required DateTime? echeance,
    FichierChoisi? piece,
  }) => _traduire(() async {
    final problemes = verifierTp(
      titre: titre,
      consigne: consigne,
      echeance: echeance,
      maintenant: _horloge(),
      piece: piece,
    );
    if (problemes.isNotEmpty) throw TravailRefuse(problemes);
    final j = await client.envoyerFormulaire('/api/tps', {
      'seance': seanceId,
      'titre': titre.trim(),
      'consigne': consigne.trim(),
      'echeance': dateApi(echeance!),
    }, fichier: piece);
    return Tp.depuisJson(objet(j));
  });

  @override
  Future<Rendu> deposer(
    Stagiaire stagiaire,
    String tpId,
    FichierChoisi? fichier,
  ) => _traduire(() async {
    if (fichier == null) {
      throw const TravailRefuse([
        ProblemeTravail('Choisissez un fichier.', ChampTravail.fichier),
      ]);
    }
    final problemes = verifierFichier(fichier);
    if (problemes.isNotEmpty) throw TravailRefuse(problemes);
    final j = await client.envoyerFormulaire(
      '/api/tps/$tpId/rendu',
      const {},
      fichier: fichier,
    );
    return Rendu.depuisJson(objet(j));
  });

  @override
  Future<void> reinitialiser() =>
      Future.error(UnsupportedError('Réinitialisation réservée au serveur.'));
}
