import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'donnees/api/authentification_api.dart';
import 'donnees/api/client_api.dart';
import 'donnees/api/demandes_api.dart';
import 'donnees/api/fichiers_serveur.dart';
import 'donnees/api/planning_api.dart';
import 'donnees/api/travaux_api.dart';
import 'donnees/planning_fictif.dart';
import 'donnees/preferences_locales.dart';
import 'etat/session.dart';

/// Adresse de l'API, donnée au lancement sans modifier le code :
///   flutter run --dart-define=CMC_API_URL=http://192.168.1.2:8000
/// Vide : démonstration sur un seul téléphone, données enregistrées dessus.
const urlApi = String.fromEnvironment('CMC_API_URL');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final Session session;
  if (urlApi.isEmpty) {
    session = Session(
      planning: PlanningFictif(),
      preferences: PreferencesAppareil(),
    );
  } else {
    final client = ClientApi(url: urlApi);
    session = Session(
      planning: PlanningApi(client),
      preferences: PreferencesAppareil(),
      travaux: TravauxApi(client),
      demandes: DemandesApi(client),
      fichiers: FichiersServeur(client),
      authentification: AuthentificationApi(client),
    );
  }
  await session.demarrer();
  runApp(CmcConnect(session: session));
}
