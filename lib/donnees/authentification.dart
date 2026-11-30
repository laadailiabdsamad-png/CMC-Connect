import '../modeles/compte.dart';

/// Ouverture de session. En local, choisir un profil suffit ; avec l'API,
/// le serveur vérifie le mot de passe et renvoie le compte avec ses droits.
abstract interface class Authentification {
  bool get motDePasseRequis;

  /// Serveur utilisé, par exemple « 192.168.1.2:8000 » ; null en local.
  String? get serveur;

  /// Le compte de la session déjà ouverte sur cet appareil, s'il y en a une.
  Future<Compte?> reprendre();

  /// Lève [ConnexionRefusee] si le mot de passe est faux.
  Future<Compte> connecter(Compte profil, String motDePasse);

  Future<void> deconnecter();
}

class ConnexionRefusee implements Exception {
  const ConnexionRefusee(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Démonstration sur un seul téléphone : pas de mot de passe.
class AuthentificationLocale implements Authentification {
  const AuthentificationLocale();

  @override
  bool get motDePasseRequis => false;

  @override
  String? get serveur => null;

  @override
  Future<Compte?> reprendre() async => null;

  @override
  Future<Compte> connecter(Compte profil, String motDePasse) async => profil;

  @override
  Future<void> deconnecter() async {}
}
