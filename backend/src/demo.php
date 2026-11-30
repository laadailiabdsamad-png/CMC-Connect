<?php

declare(strict_types=1);

/**
 * Migrations et données de démonstration. Tout est relançable : les comptes
 * et les listes sont mis à jour sans doublon, et les travaux, rendus et
 * demandes ne sont jamais effacés.
 */

function appliquerMigrations(PDO $pdo, callable $journal): void
{
    $pdo->exec('CREATE TABLE IF NOT EXISTS migrations (nom VARCHAR(120) PRIMARY KEY, appliquee_le DATETIME NOT NULL) ENGINE=InnoDB');
    $faites = $pdo->query('SELECT nom FROM migrations')->fetchAll(PDO::FETCH_COLUMN);
    $fichiers = glob(__DIR__ . '/../migrations/*.sql');
    sort($fichiers);
    foreach ($fichiers as $fichier) {
        $nom = basename($fichier);
        if (in_array($nom, $faites, true)) {
            continue;
        }
        $sql = preg_replace('/^\s*--.*$/m', '', file_get_contents($fichier));
        foreach (array_filter(array_map('trim', preg_split('/;\s*$/m', $sql))) as $instruction) {
            $pdo->exec($instruction);
        }
        $pdo->prepare('INSERT INTO migrations (nom, appliquee_le) VALUES (?, ?)')->execute([$nom, enSql(maintenant())]);
        $journal("Migration appliquée : $nom");
    }
}

const POLES_DEMO = [
    'pole-digital' => 'Digital et Intelligence Artificielle',
    'pole-gestion' => 'Gestion et Commerce',
];

const GROUPES_DEMO = [
    ['dev-201', 'DEV 201', 'Développement Digital, option Applications Mobiles', '2e année', 'pole-digital', 1],
    ['dev-101', 'DEV 101', 'Développement Digital', '1re année', 'pole-digital', 2],
    ['id-102', 'ID 102', 'Infrastructure Digitale', '1re année', 'pole-digital', 3],
    ['ge-102', 'GE 102', 'Gestion des Entreprises', '1re année', 'pole-gestion', 4],
];

const MODULES_DEMO = [
    'pole-digital' => [
        'Bases de données', 'Conception d’interfaces', 'Développement mobile', 'Gestion de projet',
        'Programmation Dart', 'Réseaux informatiques', 'Systèmes d’exploitation',
    ],
    'pole-gestion' => ['Bureautique', 'Communication professionnelle', 'Comptabilité générale', 'Droit commercial'],
];

const FORMATEURS_DEMO = ['M. Amrani', 'M. Berrada', 'M. Chraibi', 'Mme Alaoui', 'Mme Bennani', 'Mme Idrissi', 'Mme Tazi'];
const SALLES_DEMO = ['A02', 'A04', 'A11', 'B05', 'B08', 'B12', 'C03', 'C07'];

// id, identifiant, rôle, nom, ordre, groupe, pôle
const UTILISATEURS_DEMO = [
    ['stagiaire-ines', 'ines', 'stagiaire', 'Inès', 1, 'dev-201', null],
    ['stagiaire-yassine', 'yassine', 'stagiaire', 'Yassine', 2, 'ge-102', null],
    ['formateur-amrani', 'amrani', 'formateur', 'M. Amrani', 3, null, null],
    ['chef-digital', 'chef.digital', 'chef', 'Chef du pôle Digital', 4, null, 'pole-digital'],
    ['gestionnaire-scolarite', 'scolarite', 'gestionnaire', 'Gestionnaire · Scolarité', 5, null, null],
];

const AFFECTATIONS_DEMO = [
    ['formateur-amrani', 'dev-201', 'Développement mobile'],
    ['formateur-amrani', 'dev-201', 'Programmation Dart'],
    ['formateur-amrani', 'dev-101', 'Développement mobile'],
];

// numéro, groupe, jour ouvré (0 = jour de départ), heure, minute, durée, module, formateur, salle, publiée
const SEANCES_DEMO = [
    [1, 'dev-201', 0, 10, 0, 120, 'Développement mobile', 'M. Amrani', 'B12', true],
    [2, 'dev-201', 0, 14, 0, 120, 'Conception d’interfaces', 'Mme Tazi', 'B05', true],
    [3, 'dev-201', 1, 8, 30, 120, 'Programmation Dart', 'M. Amrani', 'B12', true],
    [4, 'dev-201', 2, 10, 0, 120, 'Gestion de projet', 'Mme Idrissi', 'C03', true],
    [5, 'dev-101', 0, 8, 0, 120, 'Bases de données', 'M. Berrada', 'B08', true],
    [6, 'dev-101', 1, 14, 0, 120, 'Développement mobile', 'M. Amrani', 'C07', true],
    [7, 'id-102', 1, 10, 0, 120, 'Réseaux informatiques', 'M. Berrada', 'C03', true],
    [8, 'id-102', 2, 8, 30, 120, 'Systèmes d’exploitation', 'M. Berrada', 'C07', false],
    [9, 'ge-102', 0, 14, 0, 120, 'Comptabilité générale', 'Mme Bennani', 'A04', true],
    [10, 'ge-102', 1, 8, 30, 120, 'Droit commercial', 'M. Chraibi', 'A11', true],
    [11, 'ge-102', 1, 11, 0, 120, 'Bureautique', 'M. Chraibi', 'B08', true],
    [12, 'ge-102', 2, 8, 30, 120, 'Communication professionnelle', 'Mme Alaoui', 'A02', true],
];

function estWeekend(DateTimeImmutable $jour): bool
{
    return (int) $jour->format('N') > 5;
}

/** Premier jour ouvré dont 10 h est encore à venir, comme dans l'application. */
function ancrageDemo(DateTimeImmutable $maintenant): DateTimeImmutable
{
    $jour = $maintenant->setTime(0, 0);
    while (estWeekend($jour) || $jour->setTime(10, 0) <= $maintenant) {
        $jour = $jour->modify('+1 day');
    }
    return $jour;
}

function ajouterJoursOuvres(DateTimeImmutable $depart, int $nombre): DateTimeImmutable
{
    $jour = $depart;
    while ($nombre > 0) {
        $jour = $jour->modify('+1 day');
        if (!estWeekend($jour)) {
            $nombre--;
        }
    }
    return $jour;
}

/**
 * Données de démonstration.
 *
 * @param bool $replanifier remet les douze séances de démonstration à leur
 *   état de départ (B12 publiée), à partir d'aujourd'hui. Sans cette option,
 *   elles ne sont créées que si elles n'existent pas encore.
 */
function initialiserDemo(PDO $pdo, string $motDePasseDemo, bool $replanifier, callable $journal): void
{
    $pdo->beginTransaction();
    $q = $pdo->prepare('INSERT INTO poles (id, nom) VALUES (?, ?) ON DUPLICATE KEY UPDATE nom = VALUES(nom)');
    foreach (POLES_DEMO as $id => $nom) {
        $q->execute([$id, $nom]);
    }
    $q = $pdo->prepare(
        'INSERT INTO groupes (id, code, filiere, annee, pole_id, ordre) VALUES (?, ?, ?, ?, ?, ?)
         ON DUPLICATE KEY UPDATE code = VALUES(code), filiere = VALUES(filiere), annee = VALUES(annee), pole_id = VALUES(pole_id), ordre = VALUES(ordre)'
    );
    foreach (GROUPES_DEMO as $g) {
        $q->execute($g);
    }
    $q = $pdo->prepare('INSERT IGNORE INTO modules (pole_id, nom) VALUES (?, ?)');
    foreach (MODULES_DEMO as $pole => $modules) {
        foreach ($modules as $m) {
            $q->execute([$pole, $m]);
        }
    }
    $q = $pdo->prepare('INSERT IGNORE INTO formateurs (nom) VALUES (?)');
    foreach (FORMATEURS_DEMO as $f) {
        $q->execute([$f]);
    }
    $q = $pdo->prepare('INSERT IGNORE INTO salles (nom) VALUES (?)');
    foreach (SALLES_DEMO as $s) {
        $q->execute([$s]);
    }

    $existant = $pdo->prepare('SELECT mot_de_passe_hash FROM utilisateurs WHERE id = ?');
    $q = $pdo->prepare(
        'INSERT INTO utilisateurs (id, identifiant, role, nom, ordre, groupe_id, pole_id, mot_de_passe_hash)
         VALUES (?, ?, ?, ?, ?, ?, ?, ?)
         ON DUPLICATE KEY UPDATE identifiant = VALUES(identifiant), role = VALUES(role), nom = VALUES(nom),
           ordre = VALUES(ordre), groupe_id = VALUES(groupe_id), pole_id = VALUES(pole_id),
           mot_de_passe_hash = VALUES(mot_de_passe_hash)'
    );
    foreach (UTILISATEURS_DEMO as $u) {
        $existant->execute([$u[0]]);
        $hash = $existant->fetchColumn();
        // Le hachage n'est recalculé que si le mot de passe de démonstration a changé.
        if ($hash === false || !password_verify($motDePasseDemo, $hash)) {
            $hash = password_hash($motDePasseDemo, PASSWORD_DEFAULT);
        }
        $q->execute([...$u, $hash]);
    }
    $q = $pdo->prepare('INSERT IGNORE INTO affectations (utilisateur_id, groupe_id, module) VALUES (?, ?, ?)');
    foreach (AFFECTATIONS_DEMO as $a) {
        $q->execute($a);
    }

    $nbDemo = (int) $pdo->query("SELECT COUNT(*) FROM seances WHERE id LIKE 'demo-%'")->fetchColumn();
    if ($nbDemo === 0 || $replanifier) {
        $ancrage = ancrageDemo(maintenant());
        $q = $pdo->prepare(
            'INSERT INTO seances (id, pub_groupe_id, pub_module, pub_formateur, pub_salle, pub_debut, pub_fin,
                                  br_groupe_id, br_module, br_formateur, br_salle, br_debut, br_fin,
                                  salle_precedente, modifiee_le, modifiee_par)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, NULL, ?, NULL)
             ON DUPLICATE KEY UPDATE
               pub_groupe_id = VALUES(pub_groupe_id), pub_module = VALUES(pub_module),
               pub_formateur = VALUES(pub_formateur), pub_salle = VALUES(pub_salle),
               pub_debut = VALUES(pub_debut), pub_fin = VALUES(pub_fin),
               br_groupe_id = VALUES(br_groupe_id), br_module = VALUES(br_module),
               br_formateur = VALUES(br_formateur), br_salle = VALUES(br_salle),
               br_debut = VALUES(br_debut), br_fin = VALUES(br_fin),
               salle_precedente = NULL, modifiee_le = VALUES(modifiee_le), modifiee_par = NULL'
        );
        foreach (SEANCES_DEMO as [$n, $groupe, $jour, $h, $m, $duree, $module, $formateur, $salle, $publiee]) {
            $debut = ajouterJoursOuvres($ancrage, $jour)->setTime($h, $m);
            $details = [$groupe, $module, $formateur, $salle, enSql($debut), enSql($debut->modify("+$duree minutes"))];
            $vide = array_fill(0, 6, null);
            $q->execute([
                "demo-$n",
                ...($publiee ? $details : $vide),
                ...($publiee ? $vide : $details),
                enSql(maintenant()),
            ]);
        }
        $journal(($nbDemo === 0 ? 'Planning de démonstration créé' : 'Planning de démonstration remis à zéro')
            . ' à partir du ' . $ancrage->format('d/m/Y') . ' (Inès : 10 h, salle B12).');
    } else {
        $journal("Planning conservé ($nbDemo séances de démonstration déjà présentes).");
    }
    $pdo->commit();

    $compte = fn (string $table) => (int) $pdo->query("SELECT COUNT(*) FROM $table")->fetchColumn();
    $journal(sprintf(
        'Comptes : %d · séances : %d · TP : %d · rendus : %d · supports : %d · demandes : %d',
        $compte('utilisateurs'), $compte('seances'), $compte('tps'), $compte('rendus'),
        $compte('supports'), $compte('demandes'),
    ));
}
