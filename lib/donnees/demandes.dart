import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../modeles/compte.dart';
import '../modeles/demandes.dart';
import '../modeles/planification.dart';
import 'planning_fictif.dart';

/// Demandes de documents, partagées entre l'espace stagiaire et l'espace
/// gestionnaire. Chaque méthode reçoit le compte connecté : un stagiaire ne
/// lit que ses demandes, seul un gestionnaire change leur état.
///
/// Aujourd'hui : `DemandesLocales`, enregistré sur le téléphone. Avec l'API,
/// le serveur déduira le compte et ses droits de la session.
abstract interface class DemandesRepository {
  Future<List<Demande>> mesDemandes(Stagiaire stagiaire);

  /// Crée la demande à l'état « Reçue ». Si une demande de ce document est
  /// déjà en cours pour ce stagiaire, la renvoie sans en créer d'autre.
  /// Lève `EnregistrementImpossible`.
  Future<Demande> demander(Stagiaire stagiaire, TypeDocument type);

  /// Toutes les demandes, les plus récentes d'abord.
  Future<List<Demande>> toutesLesDemandes(Gestionnaire gestionnaire);

  /// « Reçue » → « En traitement ». Lève [DemandeRefusee] ou
  /// `EnregistrementImpossible`.
  Future<Demande> commencerTraitement(Gestionnaire gestionnaire, String id);

  /// « En traitement » → « Prête au retrait », avec le lieu de retrait.
  /// Lève [DemandeRefusee] ou `EnregistrementImpossible`.
  Future<Demande> marquerPrete(
    Gestionnaire gestionnaire,
    String id,
    String lieu,
  );

  Future<void> reinitialiser();
}

class StockageDemandes implements StockagePlanning {
  final _prefs = SharedPreferencesAsync();
  static const _cle = 'demandes.demo.v1';

  @override
  Future<String?> lire() => _prefs.getString(_cle);

  @override
  Future<void> ecrire(String contenu) => _prefs.setString(_cle, contenu);
}

/// Demandes de démonstration, enregistrées sur le téléphone. Les opérations
/// passent une par une : deux appuis rapprochés sur « Envoyer la demande »
/// ne créent qu'une demande.
class DemandesLocales implements DemandesRepository {
  DemandesLocales({DateTime Function()? horloge, StockagePlanning? stockage})
    : _horloge = horloge ?? DateTime.now,
      _stockage = stockage ?? StockageDemandes();

  final DateTime Function() _horloge;
  final StockagePlanning _stockage;

  Map<String, Demande>? _demandes;
  int _compteur = 0;
  Future<void> _file = Future.value();

  Future<T> _exclusif<T>(Future<T> Function() action) {
    final resultat = _file.then((_) => action());
    _file = resultat.then((_) {}, onError: (_) {});
    return resultat;
  }

  Future<Map<String, Demande>> _charger() async {
    if (_demandes case final d?) return d;
    final contenu = await _stockage.lire();
    if (contenu != null) {
      try {
        final j = jsonDecode(contenu) as Map<String, Object?>;
        final liste = [
          for (final d in j['demandes']! as List)
            Demande.depuisJson((d as Map).cast<String, Object?>()),
        ];
        _compteur = j['compteur']! as int;
        return _demandes = {for (final d in liste) d.id: d};
      } on Object {
        // Contenu illisible : on repart sans demande.
      }
    }
    return _demandes = {};
  }

  /// Écrit d'abord ; l'état en mémoire ne change que si l'écriture réussit.
  Future<Demande> _enregistrer(Demande demande) async {
    final suivant = {...await _charger(), demande.id: demande};
    try {
      await _stockage.ecrire(
        jsonEncode({
          'compteur': _compteur,
          'demandes': [for (final d in suivant.values) d.enJson()],
        }),
      );
    } on Object {
      throw const EnregistrementImpossible();
    }
    _demandes = suivant;
    return demande;
  }

  static List<Demande> _recentesDabord(Iterable<Demande> demandes) =>
      [...demandes]..sort((a, b) => b.deposeLe.compareTo(a.deposeLe));

  @override
  Future<List<Demande>> mesDemandes(Stagiaire stagiaire) => _exclusif(() async {
    final toutes = await _charger();
    return _recentesDabord(
      toutes.values.where((d) => d.stagiaireId == stagiaire.id),
    );
  });

  @override
  Future<Demande> demander(Stagiaire stagiaire, TypeDocument type) =>
      _exclusif(() async {
        final toutes = await _charger();
        // Sans étape « Retiré » dans cette version, une demande reste en
        // cours jusqu'à la remise du document.
        for (final d in toutes.values) {
          if (d.stagiaireId == stagiaire.id && d.type == type) return d;
        }
        final suivant = _compteur + 1;
        final demande = Demande(
          id: 'demande-${_horloge().millisecondsSinceEpoch}-$suivant',
          type: type,
          stagiaireId: stagiaire.id,
          stagiaireNom: stagiaire.prenom,
          groupeId: stagiaire.groupeId,
          groupe: stagiaire.groupe,
          filiere: stagiaire.filiere,
          annee: stagiaire.annee,
          historique: [EtapeDemande(etat: EtatDemande.recue, le: _horloge())],
        );
        _compteur = suivant;
        try {
          return await _enregistrer(demande);
        } on EnregistrementImpossible {
          _compteur = suivant - 1;
          rethrow;
        }
      });

  @override
  Future<List<Demande>> toutesLesDemandes(Gestionnaire gestionnaire) =>
      _exclusif(() async => _recentesDabord((await _charger()).values));

  Future<Demande> _avancer(
    String id,
    EtatDemande attendu,
    EtapeDemande etape,
  ) => _exclusif(() async {
    final demande = (await _charger())[id];
    if (demande == null) {
      throw const DemandeRefusee('Cette demande n’existe plus.');
    }
    if (demande.etat != attendu) {
      throw DemandeRefusee(
        'Cette demande est déjà « ${demande.etat.libelle} ». '
        'Actualisez la liste.',
      );
    }
    return _enregistrer(demande.avecEtape(etape));
  });

  @override
  Future<Demande> commencerTraitement(Gestionnaire gestionnaire, String id) =>
      _avancer(
        id,
        EtatDemande.recue,
        EtapeDemande(etat: EtatDemande.enTraitement, le: _horloge()),
      );

  @override
  Future<Demande> marquerPrete(
    Gestionnaire gestionnaire,
    String id,
    String lieu,
  ) {
    final propre = lieu.trim();
    if (propre.isEmpty) {
      return Future.error(const DemandeRefusee('Indiquez le lieu de retrait.'));
    }
    return _avancer(
      id,
      EtatDemande.enTraitement,
      EtapeDemande(etat: EtatDemande.prete, le: _horloge(), lieu: propre),
    );
  }

  @override
  Future<void> reinitialiser() => _exclusif(() async {
    _compteur = 0;
    try {
      await _stockage.ecrire(jsonEncode({'compteur': 0, 'demandes': []}));
    } on Object {
      throw const EnregistrementImpossible();
    }
    _demandes = {};
  });
}
