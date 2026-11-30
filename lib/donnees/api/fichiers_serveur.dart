import 'dart:io';

import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../../modeles/travaux.dart';
import '../fichiers.dart';
import 'client_api.dart';

/// Pièces jointes stockées sur le serveur : on les télécharge (avec le jeton
/// de session, le serveur vérifie le droit) dans le cache de l'application,
/// puis on les ouvre avec l'application adaptée du téléphone.
class FichiersServeur implements FichiersAppareil {
  FichiersServeur(this.client, {FichiersAppareil? systeme})
    : _systeme = systeme ?? FichiersSysteme();

  final ClientApi client;
  final FichiersAppareil _systeme;

  @override
  Future<FichierChoisi?> choisir() => _systeme.choisir();

  @override
  Future<String?> ouvrir(PieceJointe piece) async {
    final List<int> octets;
    try {
      octets = await client.telecharger(piece.chemin);
    } on ServeurInjoignable {
      return 'Le téléchargement de « ${piece.nom} » a échoué : le serveur '
          'est injoignable. Vérifiez le Wi-Fi puis réessayez.';
    } on SessionExpiree {
      return 'Votre session a expiré : reconnectez-vous pour ouvrir ce fichier.';
    } on RefusServeur catch (refus) {
      return refus.message;
    } on Object {
      return 'Le téléchargement de « ${piece.nom} » a échoué. Réessayez.';
    }
    final File fichier;
    try {
      final dossier = await Directory(
        '${(await getTemporaryDirectory()).path}/telechargements',
      ).create(recursive: true);
      final nom = piece.nom.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      fichier = await File('${dossier.path}/${piece.id}-$nom')
          .writeAsBytes(octets, flush: true);
    } on Object {
      return 'Le fichier n’a pas pu être enregistré sur le téléphone.';
    }
    final resultat = await OpenFilex.open(fichier.path);
    return switch (resultat.type) {
      ResultType.done => null,
      ResultType.noAppToOpen =>
        'Aucune application de ce téléphone ne sait ouvrir « ${piece.nom} ».',
      _ => 'Le fichier n’a pas pu être ouvert.',
    };
  }
}
