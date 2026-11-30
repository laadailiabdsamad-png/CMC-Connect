import '../../modeles/compte.dart';
import '../authentification.dart';
import 'client_api.dart';
import 'json_api.dart';

/// Session ouverte auprès de l'API : le jeton reste sur l'appareil jusqu'à
/// « Changer de compte ».
class AuthentificationApi implements Authentification {
  AuthentificationApi(this.client);

  final ClientApi client;

  @override
  bool get motDePasseRequis => true;

  @override
  String? get serveur => client.adresse;

  @override
  Future<Compte?> reprendre() async {
    if (await client.jeton() == null) return null;
    try {
      return compteDepuisJson(objet(await client.lire('/api/moi')));
    } on SessionExpiree {
      await client.retenirJeton(null);
      return null;
    }
  }

  @override
  Future<Compte> connecter(Compte profil, String motDePasse) async {
    try {
      final j = objet(
        await client.envoyer('POST', '/api/connexion', {
          'identifiant': profil.id,
          'motDePasse': motDePasse,
        }),
      );
      await client.retenirJeton(j['jeton']! as String);
      return compteDepuisJson(objet(j['compte']));
    } on SessionExpiree {
      throw const ConnexionRefusee('Mot de passe incorrect.');
    }
  }

  @override
  Future<void> deconnecter() async {
    try {
      await client.envoyer('POST', '/api/deconnexion');
    } on Object {
      // Le jeton est oublié de toute façon ; il expirera côté serveur.
    }
    await client.retenirJeton(null);
  }
}
