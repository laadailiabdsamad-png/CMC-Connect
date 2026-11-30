import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cmc_connect/app.dart';
import 'package:cmc_connect/donnees/api/authentification_api.dart';
import 'package:cmc_connect/donnees/api/client_api.dart';
import 'package:cmc_connect/donnees/api/demandes_api.dart';
import 'package:cmc_connect/donnees/api/planning_api.dart';
import 'package:cmc_connect/donnees/api/travaux_api.dart';
import 'package:cmc_connect/donnees/authentification.dart';
import 'package:cmc_connect/donnees/preferences_locales.dart';
import 'package:cmc_connect/etat/session.dart';
import 'package:cmc_connect/modeles/compte.dart';
import 'package:cmc_connect/modeles/demandes.dart';
import 'package:cmc_connect/modeles/planification.dart';
import 'package:cmc_connect/modeles/travaux.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

import 'outils.dart';

/// Faux serveur : répond selon la méthode et le chemin, et garde les
/// requêtes reçues.
class FauxServeur {
  final recues = <http.Request>[];
  final routes = <String, http.Response Function(http.Request)>{};

  /// Simule une coupure réseau.
  bool coupe = false;

  void quand(String route, Object? json, {int statut = 200}) =>
      routes[route] = (_) => http.Response(
        jsonEncode(json),
        statut,
        headers: {'content-type': 'application/json; charset=utf-8'},
      );

  late final client = MockClient((r) async {
    if (coupe) throw const SocketException('Réseau coupé');
    recues.add(r);
    final route = '${r.method} ${r.url.path}';
    final reponse = routes[route];
    if (reponse == null) return http.Response('{"erreur":"http"}', 404);
    return reponse(r);
  });

  ClientApi api({StockageJeton? jetons}) => ClientApi(
    url: 'http://serveur.test:8000',
    client: client,
    jetons: jetons ?? JetonMemoire(),
  );
}

const _ines = {
  'type': 'stagiaire',
  'id': 'stagiaire-ines',
  'identifiant': 'ines',
  'prenom': 'Inès',
  'groupeId': 'dev-201',
  'groupe': 'DEV 201',
  'filiere': 'Développement Digital, option Applications Mobiles',
  'annee': '2e année',
  'pole': 'Digital et Intelligence Artificielle',
};

const _chef = {
  'type': 'chef',
  'id': 'chef-digital',
  'identifiant': 'chef.digital',
  'nom': 'Chef du pôle Digital',
  'poleId': 'pole-digital',
  'pole': 'Digital et Intelligence Artificielle',
};

Map<String, Object?> _seance(String salle, {String? ancienne}) => {
  'id': 'demo-1',
  'module': 'Développement mobile',
  'formateur': 'M. Amrani',
  'debut': '2026-11-25T10:00:00',
  'fin': '2026-11-25T12:00:00',
  'salle': salle,
  'ancienneSalle': ancienne,
  'groupeId': 'dev-201',
  'groupe': 'DEV 201',
};

const _stagiaire = Stagiaire(
  id: 'stagiaire-ines',
  prenom: 'Inès',
  groupeId: 'dev-201',
  groupe: 'DEV 201',
  filiere: '',
  annee: '',
  pole: '',
);
const _chefPole = ChefPole(
  id: 'chef-digital',
  nom: 'Chef',
  poleId: 'pole-digital',
  pole: '',
);
const _formateur = Formateur(
  id: 'formateur-amrani',
  nom: 'M. Amrani',
  affectations: [],
);

void main() {
  setUp(preferencesVides);

  group('Client API', () {
    test('le jeton de session accompagne chaque requête', () async {
      final serveur = FauxServeur()
        ..quand('GET /api/seances', [_seance('B12')]);
      final jetons = JetonMemoire()..jeton = 'a' * 64;
      final seances = await PlanningApi(serveur.api(jetons: jetons))
          .seances(_stagiaire);
      expect(seances.single.salle, 'B12');
      expect(
        serveur.recues.single.headers['Authorization'],
        'Bearer ${'a' * 64}',
      );
    });

    test('coupure réseau : ServeurInjoignable, rien n’est inventé', () async {
      final serveur = FauxServeur()..coupe = true;
      await expectLater(
        PlanningApi(serveur.api()).seances(_stagiaire),
        throwsA(isA<ServeurInjoignable>()),
      );
    });

    test('session expirée : SessionExpiree', () async {
      final serveur = FauxServeur()
        ..quand('GET /api/seances', {
          'erreur': 'http',
          'message': 'x',
        }, statut: 401);
      await expectLater(
        PlanningApi(serveur.api()).seances(_stagiaire),
        throwsA(isA<SessionExpiree>()),
      );
    });

    test('erreur 500 : ErreurServeur', () async {
      final serveur = FauxServeur()
        ..quand('GET /api/demandes', {'erreur': 'serveur'}, statut: 500);
      await expectLater(
        DemandesApi(serveur.api()).mesDemandes(_stagiaire),
        throwsA(isA<ErreurServeur>()),
      );
    });
  });

  group('Planning', () {
    test('conflit refusé par le serveur : message et champ conservés', () async {
      final serveur = FauxServeur()
        ..quand('POST /api/pole/seances/demo-1/publier', {
          'erreur': 'refus',
          'problemes': [
            {
              'message':
                  'Salle B08 déjà réservée de 11${nb}h à 13${nb}h (groupe DEV 101).',
              'champ': 'salle',
            },
          ],
        }, statut: 409);
      await expectLater(
        PlanningApi(serveur.api()).publier(_chefPole, 'demo-1'),
        throwsA(
          isA<PlanningRefuse>().having(
            (r) => (r.problemes.single.message, r.problemes.single.champ),
            'problème',
            (
              'Salle B08 déjà réservée de 11${nb}h à 13${nb}h (groupe DEV 101).',
              Champ.salle,
            ),
          ),
        ),
      );
    });

    test(
      'brouillon : les détails partent tels que le serveur les attend',
      () async {
        final details = DetailsSeance(
          groupeId: 'dev-201',
          module: 'Développement mobile',
          formateur: 'M. Amrani',
          salle: 'B08',
          debut: DateTime(2026, 11, 25, 10),
          fin: DateTime(2026, 11, 25, 12),
        );
        final serveur = FauxServeur()
          ..quand('PUT /api/pole/seances/demo-1', {
            'id': 'demo-1',
            'publiee': {...details.enJson(), 'salle': 'B12'},
            'brouillon': details.enJson(),
            'sallePrecedente': null,
          });
        final s = await PlanningApi(serveur.api())
            .enregistrerBrouillon(_chefPole, details, seanceId: 'demo-1');
        expect(s.etat, EtatSeance.modificationEnAttente);
        expect(s.changements, ['B12 → B08']);
        final corps = jsonDecode(serveur.recues.single.body) as Map;
        expect(
          (corps['salle'], corps['debut']),
          ('B08', '2026-11-25T10:00:00.000'),
        );
      },
    );
  });

  group('Travaux', () {
    test('rendu : le fichier part en une requête multipart', () async {
      final serveur = FauxServeur()
        ..quand('POST /api/tps/tp-1/rendu', {
          'id': 'rendu-1',
          'tp': 'tp-1',
          'stagiaire': 'stagiaire-ines',
          'stagiaireNom': 'Inès',
          'piece': {
            'id': 'f1',
            'nom': 'reponse.txt',
            'taille': 7,
            'chemin': '/api/fichiers/f1',
          },
          'deposeLe': '2026-11-25T09:00:00',
        }, statut: 201);
      final rendu = await TravauxApi(serveur.api())
          .deposer(_stagiaire, 'tp-1', fichierTexte('reponse.txt', 'réponse'));
      expect(rendu.piece.chemin, '/api/fichiers/f1');
      final corps = serveur.recues.single.body;
      expect(
        serveur.recues.single.headers['content-type'],
        startsWith('multipart/form-data'),
      );
      expect(corps, contains('filename="reponse.txt"'));
      expect(corps, contains('réponse'));
    });

    test('fichier trop lourd : refusé avant tout envoi', () async {
      final serveur = FauxServeur();
      await expectLater(
        TravauxApi(serveur.api()).deposer(
          _stagiaire,
          'tp-1',
          FichierChoisi(
            nom: 'gros.mp4',
            octets: Uint8List(0),
            taille: tailleMaxFichier + 1,
          ),
        ),
        throwsA(isA<TravailRefuse>()),
      );
      expect(serveur.recues, isEmpty);
    });

    test(
      'TP hors affectation : le refus du serveur devient TravailRefuse',
      () async {
        final serveur = FauxServeur()
          ..quand('POST /api/tps', {
            'erreur': 'refus',
            'problemes': [
              {
                'message':
                    'Vous n’êtes pas affecté à ce groupe pour ce module.',
                'champ': null,
              },
            ],
          }, statut: 403);
        await expectLater(
          TravauxApi(serveur.api(), horloge: horlogeTest).publierTp(
            _formateur,
            seanceId: 'demo-9',
            titre: 'TP',
            consigne: 'Consigne',
            echeance: DateTime(2026, 11, 30, 18),
          ),
          throwsA(
            isA<TravailRefuse>().having(
              (r) => r.problemes.single.message,
              'message',
              'Vous n’êtes pas affecté à ce groupe pour ce module.',
            ),
          ),
        );
      },
    );
  });

  group('Demandes', () {
    test(
      '« Prête au retrait » : lieu et historique relus du serveur',
      () async {
        final serveur = FauxServeur()
          ..quand('GET /api/demandes', [
            {
              'id': 'demande-1',
              'type': 'attestationScolarite',
              'stagiaire': 'stagiaire-ines',
              'stagiaireNom': 'Inès',
              'groupeId': 'dev-201',
              'groupe': 'DEV 201',
              'filiere': 'DD',
              'annee': '2e année',
              'historique': [
                {'etat': 'recue', 'le': '2026-11-25T09:00:00', 'lieu': null},
                {
                  'etat': 'enTraitement',
                  'le': '2026-11-25T10:00:00',
                  'lieu': null,
                },
                {
                  'etat': 'prete',
                  'le': '2026-11-25T11:00:00',
                  'lieu': 'Bureau de la scolarité',
                },
              ],
            },
          ]);
        final d = (await DemandesApi(serveur.api()).mesDemandes(_stagiaire))
            .single;
        expect(d.etat, EtatDemande.prete);
        expect(d.lieuRetrait, 'Bureau de la scolarité');
        expect(d.historique, hasLength(3));
      },
    );
  });

  group('Connexion', () {
    test('mot de passe faux : ConnexionRefusee, aucun jeton gardé', () async {
      final jetons = JetonMemoire();
      final serveur = FauxServeur()
        ..quand('POST /api/connexion', {
          'erreur': 'http',
          'message': 'x',
        }, statut: 401);
      final auth = AuthentificationApi(serveur.api(jetons: jetons));
      await expectLater(
        auth.connecter(_stagiaire, 'faux'),
        throwsA(isA<ConnexionRefusee>()),
      );
      expect(jetons.jeton, isNull);
    });

    test(
      'le compte vient du serveur ; le jeton est gardé puis repris',
      () async {
        final jetons = JetonMemoire();
        final serveur = FauxServeur()
          ..quand('POST /api/connexion', {'jeton': 'b' * 64, 'compte': _ines})
          ..quand('GET /api/moi', _ines);
        final compte = await AuthentificationApi(serveur.api(jetons: jetons))
            .connecter(_stagiaire, 'cmc2026');
        expect((compte as Stagiaire).groupe, 'DEV 201');
        expect(jetons.jeton, 'b' * 64);
        final repris = await AuthentificationApi(serveur.api(jetons: jetons))
            .reprendre();
        expect(repris?.id, 'stagiaire-ines');
      },
    );
  });

  group('Application sur le serveur', () {
    Session sessionApi(FauxServeur serveur, StockageJeton jetons) {
      final client = serveur.api(jetons: jetons);
      return Session(
        planning: PlanningApi(client),
        preferences: PreferencesAppareil(),
        travaux: TravauxApi(client, horloge: horlogeTest),
        demandes: DemandesApi(client),
        fichiers: fichiersTest,
        authentification: AuthentificationApi(client),
        horloge: horlogeTest,
      );
    }

    FauxServeur serveurInes() => FauxServeur()
      ..quand('GET /api/comptes', [_ines, _chef])
      ..quand('POST /api/connexion', {'jeton': 'c' * 64, 'compte': _ines})
      ..quand('GET /api/moi', _ines)
      ..quand('GET /api/seances', [_seance('B12')])
      ..quand('GET /api/tps', [])
      ..quand('GET /api/supports', [])
      ..quand('GET /api/demandes', [])
      ..quand('POST /api/deconnexion', {'ok': true});

    testWidgets('mot de passe, accueil, puis B08 après actualisation', (
      tester,
    ) async {
      ecran(tester, const Size(384, 832));
      final serveur = serveurInes();
      final session = sessionApi(serveur, JetonMemoire());
      await session.demarrer();
      await tester.pumpWidget(CmcConnect(session: session));
      await tester.pumpAndSettle();
      expect(
        find.text('Données partagées · serveur serveur.test:8000'),
        findsOneWidget,
      );

      await toucher(tester, find.text('Inès'));
      await tester.tap(find.text('Se connecter'));
      await tester.pumpAndSettle();
      expect(find.text('Saisissez le mot de passe.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'cmc2026');
      await tester.tap(find.text('Se connecter'));
      await tester.pumpAndSettle();
      expect(find.textContaining('B12'), findsWidgets);

      // Le chef a publié B08 sur un autre appareil.
      serveur.quand('GET /api/seances', [_seance('B08', ancienne: 'B12')]);
      await session.rafraichir();
      await tester.pumpAndSettle();
      expect(find.textContaining('B08'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'coupure pendant l’actualisation : données gardées, échec dit',
      (tester) async {
        ecran(tester, const Size(384, 832));
        final serveur = serveurInes();
        final jetons = JetonMemoire()..jeton = 'c' * 64;
        final session = sessionApi(serveur, jetons);
        await session.demarrer();
        await tester.pumpWidget(CmcConnect(session: session));
        await tester.pumpAndSettle();
        expect(session.actif?.id, 'stagiaire-ines');
        expect(find.textContaining('B12'), findsWidgets);

        serveur.coupe = true;
        await session.rafraichir();
        await tester.pumpAndSettle();
        expect(find.textContaining('B12'), findsWidgets);
        expect(
          find.text(
            'Actualisation impossible : le serveur est injoignable. Les '
            'dernières données reçues restent affichées.',
          ),
          findsOneWidget,
        );
        serveur.coupe = false;
        await tester.tap(find.text('Réessayer'));
        await tester.pumpAndSettle();
        expect(find.textContaining('B12'), findsWidgets);
      },
    );

    testWidgets('session expirée : retour au choix du profil, message', (
      tester,
    ) async {
      ecran(tester, const Size(384, 832));
      final serveur = serveurInes();
      final session = sessionApi(serveur, JetonMemoire()..jeton = 'c' * 64);
      await session.demarrer();
      await tester.pumpWidget(CmcConnect(session: session));
      await tester.pumpAndSettle();
      serveur.quand('GET /api/seances', {
        'erreur': 'http',
        'message': 'x',
      }, statut: 401);
      await session.rafraichir();
      await tester.pumpAndSettle();
      expect(session.actif, isNull);
      expect(
        find.text('Votre session a expiré : reconnectez-vous.'),
        findsOneWidget,
      );
    });

    testWidgets('serveur injoignable au démarrage : message et Réessayer', (
      tester,
    ) async {
      ecran(tester, const Size(384, 832));
      final serveur = serveurInes()..coupe = true;
      final session = sessionApi(serveur, JetonMemoire());
      await session.demarrer();
      await tester.pumpWidget(CmcConnect(session: session));
      await tester.pumpAndSettle();
      expect(find.text('Le serveur ne répond pas.'), findsOneWidget);
      serveur.coupe = false;
      await tester.tap(find.text('Réessayer'));
      await tester.pumpAndSettle();
      expect(find.text('Inès'), findsOneWidget);
    });
  });
}
