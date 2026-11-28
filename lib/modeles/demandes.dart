import 'package:flutter/foundation.dart';

enum TypeDocument {
  attestationScolarite('Attestation de scolarité');

  const TypeDocument(this.libelle);
  final String libelle;
}

/// Étapes d'une demande. Dans cette première version, le document papier est
/// retiré au guichet : « Prête au retrait » est la dernière étape suivie.
enum EtatDemande {
  recue('Reçue'),
  enTraitement('En traitement'),
  prete('Prête au retrait');

  const EtatDemande(this.libelle);
  final String libelle;
}

/// Un changement d'état, daté.
@immutable
class EtapeDemande {
  const EtapeDemande({required this.etat, required this.le, this.lieu});

  final EtatDemande etat;
  final DateTime le;

  /// Lieu de retrait, renseigné pour l'étape « Prête au retrait ».
  final String? lieu;

  Map<String, Object> enJson() => {
    'etat': etat.name,
    'le': le.toIso8601String(),
    'lieu': ?lieu,
  };

  static EtapeDemande depuisJson(Map<String, Object?> j) => EtapeDemande(
    etat: EtatDemande.values.byName(j['etat']! as String),
    le: DateTime.parse(j['le']! as String),
    lieu: j['lieu'] as String?,
  );
}

/// Une demande de document. Les informations du stagiaire sont recopiées au
/// dépôt : elles figurent sur le document tel qu'il a été demandé.
@immutable
class Demande {
  const Demande({
    required this.id,
    required this.type,
    required this.stagiaireId,
    required this.stagiaireNom,
    required this.groupeId,
    required this.groupe,
    required this.filiere,
    required this.annee,
    required this.historique,
  });

  final String id;
  final TypeDocument type;
  final String stagiaireId;
  final String stagiaireNom;
  final String groupeId;
  final String groupe;
  final String filiere;
  final String annee;

  /// Du dépôt à l'étape actuelle, dans l'ordre.
  final List<EtapeDemande> historique;

  EtatDemande get etat => historique.last.etat;
  DateTime get deposeLe => historique.first.le;
  DateTime get modifieeLe => historique.last.le;
  String? get lieuRetrait =>
      etat == EtatDemande.prete ? historique.last.lieu : null;

  Demande avecEtape(EtapeDemande etape) => Demande(
    id: id,
    type: type,
    stagiaireId: stagiaireId,
    stagiaireNom: stagiaireNom,
    groupeId: groupeId,
    groupe: groupe,
    filiere: filiere,
    annee: annee,
    historique: [...historique, etape],
  );

  Map<String, Object> enJson() => {
    'id': id,
    'type': type.name,
    'stagiaire': stagiaireId,
    'stagiaireNom': stagiaireNom,
    'groupeId': groupeId,
    'groupe': groupe,
    'filiere': filiere,
    'annee': annee,
    'historique': [for (final e in historique) e.enJson()],
  };

  static Demande depuisJson(Map<String, Object?> j) => Demande(
    id: j['id']! as String,
    type: TypeDocument.values.byName(j['type']! as String),
    stagiaireId: j['stagiaire']! as String,
    stagiaireNom: j['stagiaireNom']! as String,
    groupeId: j['groupeId']! as String,
    groupe: j['groupe']! as String,
    filiere: j['filiere']! as String,
    annee: j['annee']! as String,
    historique: [
      for (final e in j['historique']! as List)
        EtapeDemande.depuisJson((e as Map).cast<String, Object?>()),
    ],
  );
}

/// Action refusée : mauvaise étape, lieu manquant, demande inconnue.
class DemandeRefusee implements Exception {
  const DemandeRefusee(this.message);

  final String message;

  @override
  String toString() => message;
}
