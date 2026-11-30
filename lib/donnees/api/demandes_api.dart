import '../../modeles/compte.dart';
import '../../modeles/demandes.dart';
import '../demandes.dart';
import 'client_api.dart';
import 'json_api.dart';

/// Demandes de documents enregistrées sur le serveur. Un stagiaire n'y lit
/// que les siennes ; seul un gestionnaire change leur état.
class DemandesApi implements DemandesRepository {
  DemandesApi(this.client);

  final ClientApi client;

  static Future<T> _traduire<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on RefusServeur catch (refus) {
      throw DemandeRefusee(refus.message);
    }
  }

  Future<List<Demande>> _liste() async =>
      liste(await client.lire('/api/demandes'))
          .map(Demande.depuisJson)
          .toList();

  @override
  Future<List<Demande>> mesDemandes(Stagiaire stagiaire) => _liste();

  @override
  Future<List<Demande>> toutesLesDemandes(Gestionnaire gestionnaire) =>
      _liste();

  @override
  Future<Demande> demander(Stagiaire stagiaire, TypeDocument type) =>
      _traduire(() async {
        final j = await client.envoyer('POST', '/api/demandes', {
          'type': type.name,
        });
        return Demande.depuisJson(objet(j));
      });

  @override
  Future<Demande> commencerTraitement(Gestionnaire gestionnaire, String id) =>
      _traduire(() async {
        final j = await client.envoyer('POST', '/api/demandes/$id/traitement');
        return Demande.depuisJson(objet(j));
      });

  @override
  Future<Demande> marquerPrete(
    Gestionnaire gestionnaire,
    String id,
    String lieu,
  ) => _traduire(() async {
    if (lieu.trim().isEmpty) {
      throw const DemandeRefusee('Indiquez le lieu de retrait.');
    }
    final j = await client.envoyer('POST', '/api/demandes/$id/prete', {
      'lieu': lieu.trim(),
    });
    return Demande.depuisJson(objet(j));
  });

  @override
  Future<void> reinitialiser() =>
      Future.error(UnsupportedError('Réinitialisation réservée au serveur.'));
}
