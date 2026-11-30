import '../../modeles/compte.dart';
import '../../modeles/planification.dart';
import '../../modeles/seance.dart';
import '../planning_repository.dart';
import 'client_api.dart';
import 'json_api.dart';

/// Planning partagé par tous les appareils. Le serveur contrôle droits,
/// horaires et conflits ; le compte passé en paramètre ne sert qu'à
/// respecter le contrat : c'est la session qui fait foi.
class PlanningApi implements PlanningRepository {
  PlanningApi(this.client);

  final ClientApi client;

  /// Traduit un refus du serveur en refus de planning, champ compris.
  static Future<T> _traduire<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on RefusServeur catch (refus) {
      throw PlanningRefuse([
        for (final p in refus.problemes)
          Probleme(p.message, Champ.values.asNameMap()[p.champ]),
      ]);
    }
  }

  @override
  Future<List<Compte>> comptes() async =>
      liste(await client.lire('/api/comptes')).map(compteDepuisJson).toList();

  @override
  Future<List<Seance>> seances(Stagiaire stagiaire) => _seances();

  @override
  Future<List<Seance>> seancesFormateur(Formateur formateur) => _seances();

  Future<List<Seance>> _seances() async =>
      liste(await client.lire('/api/seances')).map(seanceDepuisJson).toList();

  @override
  Future<EspacePole> espacePole(ChefPole chef) => _traduire(() async {
    final j = objet(await client.lire('/api/pole'));
    List<String> textes(String cle) => [
      for (final e in j[cle]! as List) e as String,
    ];
    return EspacePole(
      groupes: liste(j['groupes']).map(groupeDepuisJson).toList(),
      modules: textes('modules'),
      formateurs: textes('formateurs'),
      salles: textes('salles'),
    );
  });

  @override
  Future<List<SeancePlanifiee>> semaine(
    ChefPole chef,
    String groupeId,
    DateTime lundi,
  ) => _traduire(() async {
    final j = await client.lire('/api/pole/semaine', {
      'groupe': groupeId,
      'lundi': dateApi(lundi),
    });
    return liste(j).map(SeancePlanifiee.depuisJson).toList();
  });

  @override
  Future<SeancePlanifiee> enregistrerBrouillon(
    ChefPole chef,
    DetailsSeance details, {
    String? seanceId,
  }) => _traduire(() async {
    final j = seanceId == null
        ? await client.envoyer('POST', '/api/pole/seances', details.enJson())
        : await client.envoyer(
            'PUT',
            '/api/pole/seances/$seanceId',
            details.enJson(),
          );
    return SeancePlanifiee.depuisJson(objet(j));
  });

  @override
  Future<SeancePlanifiee> publier(ChefPole chef, String seanceId) =>
      _traduire(() async {
        final j = await client.envoyer(
          'POST',
          '/api/pole/seances/$seanceId/publier',
        );
        return SeancePlanifiee.depuisJson(objet(j));
      });

  /// Les données du serveur sont partagées : on ne les efface pas depuis un
  /// téléphone (voir initialiser-base.ps1 -Replanifier).
  @override
  Future<void> reinitialiser() =>
      Future.error(UnsupportedError('Réinitialisation réservée au serveur.'));
}
