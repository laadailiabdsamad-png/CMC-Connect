import 'package:cmc_connect/modeles/apparence.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'outils.dart';

const _gestionnaire = 'Gestionnaire · Scolarité';
const _ligneInes = 'Inès · Groupe DEV 201';

Finder _champ(String label) => find.widgetWithText(TextField, label);

/// Inès ouvre Services > Attestation de scolarité.
Future<void> _inesOuvreLaDemande(WidgetTester tester) async {
  await toucher(tester, onglet('Services'));
  await toucher(tester, find.text('Demander'));
  expect(find.text('Attestation de scolarité'), findsOneWidget);
}

Future<void> _rechercher(WidgetTester tester, String texte) async {
  // Le champ garde le focus, comme lorsqu'on corrige sa recherche.
  await tester.enterText(_champ('Rechercher un nom ou un groupe'), texte);
  await tester.pumpAndSettle();
}

void main() {
  setUp(preferencesVides);

  testWidgets('scénario de validation : Inès, le gestionnaire, Yassine', (
    tester,
  ) async {
    ecran(tester, const Size(384, 832));
    await ouvrirApp(tester);

    // 1. Inès envoie une demande ; un double appui ne crée qu'une ligne.
    await toucher(tester, find.text('Inès'));
    await _inesOuvreLaDemande(tester);
    for (final t in [
      'Inès',
      'Développement Digital, option Applications Mobiles',
      '2e année',
      'DEV 201',
    ]) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    final envoyer = find.text('Envoyer la demande');
    await tester.ensureVisible(envoyer);
    await tester.tap(envoyer);
    await tester.tap(envoyer, warnIfMissed: false);
    await tester.pumpAndSettle();
    // Le suivi s'affiche directement.
    expect(find.text('Ma demande'), findsOneWidget);
    expect(find.text('Reçue'), findsWidgets);
    expect(
      find.text('Déposée le mercredi 25${nb}novembre à 8${nb}h'),
      findsOneWidget,
    );
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Voir ma demande'), findsOneWidget);
    expect(find.text('Demander'), findsNothing);

    // 2. Le gestionnaire retrouve la ligne avec « DEV 201 ».
    await changerDeCompte(tester, _gestionnaire);
    expect(find.text('Demandes'), findsWidgets);
    expect(find.text('1 demande'), findsOneWidget);
    await _rechercher(tester, 'DEV 201');
    expect(find.text('1 demande'), findsOneWidget);
    expect(find.text(_ligneInes), findsOneWidget);
    expect(find.text('Attestation de scolarité'), findsOneWidget);
    await toucher(tester, find.text(_ligneInes));
    await toucher(tester, find.text('Commencer le traitement'));
    expect(find.text('Traitement commencé.'), findsOneWidget);
    expect(find.text('En traitement'), findsWidgets);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    // 3. Inès voit « En traitement » sur l'accueil et dans Services.
    await changerDeCompte(tester, 'Inès');
    expect(find.text('MA DEMANDE'), findsOneWidget);
    expect(find.text('En traitement'), findsOneWidget);
    await toucher(tester, onglet('Services'));
    expect(find.text('En traitement'), findsOneWidget);

    // 4. Le gestionnaire marque la demande prête au Bureau de la scolarité.
    await changerDeCompte(tester, _gestionnaire);
    await toucher(tester, find.text(_ligneInes));
    expect(
      tester.widget<TextField>(_champ('Lieu de retrait')).controller?.text,
      'Bureau de la scolarité',
    );
    await toucher(tester, find.text('Marquer prête au retrait'));
    expect(find.text('Marquer prête au retrait ?'), findsOneWidget);
    await tester.tap(find.text('Confirmer'));
    await tester.pumpAndSettle();
    expect(find.text('Prête au retrait'), findsWidgets);
    expect(find.text('Marquer prête au retrait'), findsNothing);

    // 5. Fermeture et réouverture : Inès retrouve état, lieu, historique.
    await ouvrirApp(tester);
    await changerDeCompte(tester, 'Inès');
    expect(find.text('Prête au retrait'), findsOneWidget);
    expect(find.text('À retirer : Bureau de la scolarité'), findsOneWidget);
    await toucher(tester, find.text('MA DEMANDE'));
    expect(
      find.text(
        'Votre attestation est prête. À retirer : Bureau de la scolarité.',
      ),
      findsOneWidget,
    );
    await amener(tester, find.text('Historique'));
    for (final etape in ['Reçue', 'En traitement']) {
      expect(find.text(etape), findsOneWidget, reason: etape);
    }
    expect(
      find.text(
        'Le mercredi 25${nb}novembre à 8${nb}h · Bureau de la scolarité',
      ),
      findsOneWidget,
    );
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    // 6. Yassine ne voit aucune demande d'Inès.
    await changerDeCompte(tester, 'Yassine');
    expect(find.text('MA DEMANDE'), findsNothing);
    await toucher(tester, onglet('Services'));
    expect(find.text('Demander'), findsOneWidget);
    expect(find.text('Voir ma demande'), findsNothing);
    expect(find.text('Prête au retrait'), findsNothing);
  });

  testWidgets('échec d’enregistrement : l’état confirmé reste, puis réessai', (
    tester,
  ) async {
    ecran(tester, const Size(384, 832));
    await ouvrirApp(tester);
    await toucher(tester, find.text('Inès'));
    await _inesOuvreLaDemande(tester);

    stockageDemandesTest.panne = true;
    await toucher(tester, find.text('Envoyer la demande'));
    expect(
      find.text(
        'La demande n’a pas pu être enregistrée. Rien n’a été envoyé : '
        'réessayez.',
      ),
      findsOneWidget,
    );
    stockageDemandesTest.panne = false;
    await toucher(tester, find.text('Réessayer'));
    expect(find.text('Ma demande'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    await changerDeCompte(tester, _gestionnaire);
    await toucher(tester, find.text(_ligneInes));
    stockageDemandesTest.panne = true;
    await toucher(tester, find.text('Commencer le traitement'));
    expect(
      find.text(
        'L’enregistrement a échoué. La demande reste « Reçue » : réessayez.',
      ),
      findsOneWidget,
    );
    expect(find.text('Reçue'), findsWidgets);
    stockageDemandesTest.panne = false;
    await toucher(tester, find.text('Réessayer : commencer le traitement'));
    expect(find.text('En traitement'), findsWidgets);
  });

  testWidgets('recherche sans accents ni espaces, et filtre par état', (
    tester,
  ) async {
    ecran(tester, const Size(384, 832));
    await ouvrirApp(tester);
    for (final nom in ['Inès', 'Yassine']) {
      await toucher(tester, find.text(nom));
      await _inesOuvreLaDemande(tester);
      await toucher(tester, find.text('Envoyer la demande'));
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await toucher(tester, onglet('Profil'));
      await toucher(tester, find.text('Changer de compte'));
    }
    await toucher(tester, find.text(_gestionnaire));
    expect(find.text('2 demandes'), findsOneWidget);

    await _rechercher(tester, 'ge102');
    expect(find.text('Yassine · Groupe GE 102'), findsOneWidget);
    expect(find.text(_ligneInes), findsNothing);
    await _rechercher(tester, 'ines');
    expect(find.text(_ligneInes), findsOneWidget);
    await _rechercher(tester, 'zzz');
    expect(
      find.text('Aucune demande ne correspond à cette recherche.'),
      findsOneWidget,
    );

    await _rechercher(tester, '');
    await toucher(tester, find.widgetWithText(ChoiceChip, 'Prêtes'));
    expect(find.text('Aucune demande'), findsOneWidget);
    await toucher(tester, find.widgetWithText(ChoiceChip, 'Reçues'));
    expect(find.text('2 demandes'), findsOneWidget);
  });

  for (final (echelle, style, luminosite) in [
    (1.0, StyleApp.simple, Luminosite.clair),
    (1.0, StyleApp.liquidGlass, Luminosite.sombre),
    (2.0, StyleApp.simple, Luminosite.sombre),
    (2.0, StyleApp.liquidGlass, Luminosite.clair),
  ]) {
    testWidgets('services et gestionnaire, petit écran 320 × 568, texte × '
        '$echelle, ${style.libelle} ${luminosite.libelle}', (tester) async {
      ecran(tester, const Size(320, 568), texte: echelle);
      Future<void> verifier() =>
          verifierAccessibilite(tester, contraste: style == StyleApp.simple);
      final semantique = tester.ensureSemantics();
      final session = await ouvrirApp(tester);
      await toucher(tester, find.text('Inès'));
      await session.appliquer(Apparence(style: style, luminosite: luminosite));
      await tester.pumpAndSettle();
      await _inesOuvreLaDemande(tester);
      await verifier();
      await toucher(tester, find.text('Envoyer la demande'));
      await verifier();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await verifier();

      await changerDeCompte(tester, _gestionnaire);
      await session.appliquer(Apparence(style: style, luminosite: luminosite));
      await tester.pumpAndSettle();
      await verifier();
      await toucher(tester, find.text(_ligneInes));
      await toucher(tester, find.text('Commencer le traitement'));
      await fermerNotification(tester);
      await verifier();
      await amener(tester, find.text('Lieu de retrait'));
      await verifier();
      expect(tester.takeException(), isNull);
      semantique.dispose();
    });
  }
}
