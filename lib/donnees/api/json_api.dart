import '../../modeles/compte.dart';
import '../../modeles/seance.dart';

/// Conversion des réponses de l'API en modèles de l'application.

typedef Json = Map<String, Object?>;

Json objet(Object? o) => (o! as Map).cast<String, Object?>();

List<Json> liste(Object? o) => [for (final e in o! as List) objet(e)];

Compte compteDepuisJson(Json j) => switch (j['type']) {
  'stagiaire' => Stagiaire(
    id: j['id']! as String,
    prenom: j['prenom']! as String,
    groupeId: j['groupeId']! as String,
    groupe: j['groupe']! as String,
    filiere: j['filiere']! as String,
    annee: j['annee']! as String,
    pole: j['pole']! as String,
  ),
  'chef' => ChefPole(
    id: j['id']! as String,
    nom: j['nom']! as String,
    poleId: j['poleId']! as String,
    pole: j['pole']! as String,
  ),
  'formateur' => Formateur(
    id: j['id']! as String,
    nom: j['nom']! as String,
    affectations: [
      for (final a in liste(j['affectations']))
        Affectation(
          groupeId: a['groupeId']! as String,
          module: a['module']! as String,
        ),
    ],
  ),
  'gestionnaire' => Gestionnaire(
    id: j['id']! as String,
    nom: j['nom']! as String,
  ),
  final autre => throw FormatException('Type de compte inconnu : $autre'),
};

Seance seanceDepuisJson(Json j) => Seance(
  id: j['id']! as String,
  module: j['module']! as String,
  formateur: j['formateur']! as String,
  debut: DateTime.parse(j['debut']! as String),
  fin: DateTime.parse(j['fin']! as String),
  salle: j['salle']! as String,
  ancienneSalle: j['ancienneSalle'] as String?,
  groupeId: j['groupeId'] as String?,
  groupe: j['groupe'] as String?,
);

Groupe groupeDepuisJson(Json j) => Groupe(
  id: j['id']! as String,
  code: j['code']! as String,
  filiere: j['filiere']! as String,
  annee: j['annee']! as String,
  poleId: j['poleId']! as String,
);

/// Date envoyée au serveur : heure locale, sans fuseau, comme il la stocke.
String dateApi(DateTime d) => d.toIso8601String();
