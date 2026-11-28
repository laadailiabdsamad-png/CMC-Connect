import 'package:cmc_connect/donnees/demandes.dart';
import 'package:cmc_connect/donnees/donnees_demo.dart';
import 'package:cmc_connect/modeles/compte.dart';
import 'package:cmc_connect/modeles/demandes.dart';
import 'package:cmc_connect/modeles/planification.dart';
import 'package:flutter_test/flutter_test.dart';

import 'outils.dart';

final _ines = comptesDemo[0] as Stagiaire;
final _yassine = comptesDemo[1] as Stagiaire;
final _gestionnaire = comptesDemo.whereType<Gestionnaire>().single;
const _attestation = TypeDocument.attestationScolarite;

void main() {
  late StockageMemoire stockage;
  late DateTime maintenant;
  late DemandesLocales demandes;

  void ouvrir() =>
      demandes = DemandesLocales(horloge: () => maintenant, stockage: stockage);

  setUp(() {
    stockage = StockageMemoire();
    maintenant = DateTime(2026, 11, 25, 9);
    ouvrir();
  });

  test('la demande reprend le compte connecté, datée et « Reçue »', () async {
    final d = await demandes.demander(_ines, _attestation);
    expect(d.type.libelle, 'Attestation de scolarité');
    expect(
      (d.stagiaireNom, d.filiere, d.annee, d.groupe),
      (
        'Inès',
        'Développement Digital, option Applications Mobiles',
        '2e année',
        'DEV 201',
      ),
    );
    expect(d.etat, EtatDemande.recue);
    expect(d.deposeLe, DateTime(2026, 11, 25, 9));
  });

  test('deux envois simultanés ne créent qu’une demande', () async {
    final [a, b] = await Future.wait([
      demandes.demander(_ines, _attestation),
      demandes.demander(_ines, _attestation),
    ]);
    expect(a.id, b.id);
    expect(await demandes.mesDemandes(_ines), hasLength(1));
    expect(await demandes.toutesLesDemandes(_gestionnaire), hasLength(1));
  });

  test('chacun ne voit que ses demandes', () async {
    await demandes.demander(_ines, _attestation);
    expect(await demandes.mesDemandes(_yassine), isEmpty);
    final y = await demandes.demander(_yassine, _attestation);
    expect((await demandes.mesDemandes(_yassine)).single.id, y.id);
    expect((await demandes.mesDemandes(_ines)).single.stagiaireNom, 'Inès');
    expect(await demandes.toutesLesDemandes(_gestionnaire), hasLength(2));
  });

  test('Reçue → En traitement → Prête au retrait, chaque étape datée, '
      'conservée après redémarrage', () async {
    final d = await demandes.demander(_ines, _attestation);
    maintenant = DateTime(2026, 11, 25, 10, 15);
    await demandes.commencerTraitement(_gestionnaire, d.id);
    maintenant = DateTime(2026, 11, 26, 14);
    final prete = await demandes.marquerPrete(
      _gestionnaire,
      d.id,
      '  Bureau de la scolarité ',
    );
    expect(prete.etat, EtatDemande.prete);
    expect(prete.lieuRetrait, 'Bureau de la scolarité');

    ouvrir();
    final relue = (await demandes.mesDemandes(_ines)).single;
    expect(
      [for (final e in relue.historique) (e.etat, e.le, e.lieu)],
      [
        (EtatDemande.recue, DateTime(2026, 11, 25, 9), null),
        (EtatDemande.enTraitement, DateTime(2026, 11, 25, 10, 15), null),
        (
          EtatDemande.prete,
          DateTime(2026, 11, 26, 14),
          'Bureau de la scolarité',
        ),
      ],
    );
    // Toujours une seule demande : elle reste en cours jusqu'au retrait.
    expect((await demandes.demander(_ines, _attestation)).id, d.id);
  });

  test('les étapes se suivent dans l’ordre, avec un lieu de retrait', () async {
    final d = await demandes.demander(_ines, _attestation);
    await expectLater(
      demandes.marquerPrete(_gestionnaire, d.id, 'Bureau de la scolarité'),
      throwsA(
        isA<DemandeRefusee>().having(
          (e) => e.message,
          'message',
          'Cette demande est déjà « Reçue ». Actualisez la liste.',
        ),
      ),
    );
    await demandes.commencerTraitement(_gestionnaire, d.id);
    await expectLater(
      demandes.commencerTraitement(_gestionnaire, d.id),
      throwsA(isA<DemandeRefusee>()),
    );
    await expectLater(
      demandes.marquerPrete(_gestionnaire, d.id, '  '),
      throwsA(
        isA<DemandeRefusee>().having(
          (e) => e.message,
          'message',
          'Indiquez le lieu de retrait.',
        ),
      ),
    );
  });

  test(
    'en cas d’échec d’enregistrement, le dernier état confirmé reste',
    () async {
      final d = await demandes.demander(_ines, _attestation);
      stockage.panne = true;
      await expectLater(
        demandes.commencerTraitement(_gestionnaire, d.id),
        throwsA(isA<EnregistrementImpossible>()),
      );
      expect(
        (await demandes.mesDemandes(_ines)).single.etat,
        EtatDemande.recue,
      );
      // Réessai une fois l'enregistrement rétabli.
      stockage.panne = false;
      await demandes.commencerTraitement(_gestionnaire, d.id);
      ouvrir();
      expect(
        (await demandes.mesDemandes(_ines)).single.etat,
        EtatDemande.enTraitement,
      );
    },
  );

  test('un envoi qui échoue ne laisse aucune demande', () async {
    stockage.panne = true;
    await expectLater(
      demandes.demander(_ines, _attestation),
      throwsA(isA<EnregistrementImpossible>()),
    );
    stockage.panne = false;
    expect(await demandes.mesDemandes(_ines), isEmpty);
  });

  test('réinitialiser efface les demandes', () async {
    await demandes.demander(_ines, _attestation);
    await demandes.reinitialiser();
    expect(await demandes.toutesLesDemandes(_gestionnaire), isEmpty);
  });
}
