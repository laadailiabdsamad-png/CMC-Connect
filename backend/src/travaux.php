<?php

declare(strict_types=1);

/**
 * Supports, TP et rendus. Les fichiers sont rangés sur le serveur, hors du
 * dossier public : on ne les obtient que par /api/fichiers/{id}, après
 * contrôle des droits.
 */

const TAILLE_MAX_FICHIER = 20 * 1024 * 1024;

function dossierStockage(): string
{
    $dossier = config()['stockage'];
    if (!is_dir($dossier) && !mkdir($dossier, 0770, true) && !is_dir($dossier)) {
        throw new RuntimeException("Dossier de stockage impossible à créer : $dossier");
    }
    return $dossier;
}

function cheminFichier(string $id): string
{
    return dossierStockage() . DIRECTORY_SEPARATOR . $id;
}

function pieceJson(?array $f): ?array
{
    return $f === null ? null : [
        'id' => $f['id'],
        'nom' => $f['nom'],
        'taille' => (int) $f['taille'],
        'chemin' => '/api/fichiers/' . $f['id'],
    ];
}

/** @return array<string, array> fichiers indexés par id */
function fichiersParId(array $ids): array
{
    $ids = array_values(array_unique(array_filter($ids)));
    if (!$ids) {
        return [];
    }
    $q = bdd()->prepare('SELECT * FROM fichiers WHERE id IN (' . implode(',', array_fill(0, count($ids), '?')) . ')');
    $q->execute($ids);
    return array_column($q->fetchAll(), null, 'id');
}

function tpJson(array $t, array $fichiers): array
{
    return [
        'id' => $t['id'],
        'groupe' => $t['groupe_id'],
        'module' => $t['module'],
        'seance' => $t['seance_id'],
        'formateur' => $t['formateur_id'],
        'formateurNom' => $t['formateur_nom'],
        'titre' => $t['titre'],
        'consigne' => $t['consigne'],
        'echeance' => enIso($t['echeance']),
        'publieLe' => enIso($t['publie_le']),
        'piece' => pieceJson($fichiers[$t['fichier_id'] ?? ''] ?? null),
    ];
}

function supportJson(array $s, array $fichiers): array
{
    return [
        'id' => $s['id'],
        'groupe' => $s['groupe_id'],
        'module' => $s['module'],
        'seance' => $s['seance_id'],
        'formateur' => $s['formateur_id'],
        'formateurNom' => $s['formateur_nom'],
        'titre' => $s['titre'],
        'piece' => pieceJson($fichiers[$s['fichier_id']]),
        'publieLe' => enIso($s['publie_le']),
    ];
}

function renduJson(array $r, array $fichiers): array
{
    return [
        'id' => $r['id'],
        'tp' => $r['tp_id'],
        'stagiaire' => $r['stagiaire_id'],
        'stagiaireNom' => $r['stagiaire_nom'],
        'piece' => pieceJson($fichiers[$r['fichier_id']]),
        'deposeLe' => enIso($r['depose_le']),
    ];
}

function requete(string $sql, array $valeurs = []): array
{
    $q = bdd()->prepare($sql);
    $q->execute($valeurs);
    return $q->fetchAll();
}

/** TP publiés par le formateur, avec les rendus reçus. */
function tpsFormateur(array $u): array
{
    $tps = requete('SELECT * FROM tps WHERE formateur_id = ? ORDER BY echeance', [$u['id']]);
    $rendus = requete(
        'SELECT r.* FROM rendus r JOIN tps t ON t.id = r.tp_id WHERE t.formateur_id = ? ORDER BY r.depose_le',
        [$u['id']]
    );
    $fichiers = fichiersParId([...array_column($tps, 'fichier_id'), ...array_column($rendus, 'fichier_id')]);
    return array_map(fn (array $t) => [
        'tp' => tpJson($t, $fichiers),
        'rendus' => array_values(array_map(
            fn (array $r) => renduJson($r, $fichiers),
            array_filter($rendus, fn (array $r) => $r['tp_id'] === $t['id']),
        )),
    ], $tps);
}

/** TP du groupe du stagiaire, chacun avec son propre rendu. */
function travauxStagiaire(array $u): array
{
    $tps = requete('SELECT * FROM tps WHERE groupe_id = ? ORDER BY echeance', [$u['groupe_id']]);
    $rendus = array_column(
        requete('SELECT * FROM rendus WHERE stagiaire_id = ?', [$u['id']]),
        null,
        'tp_id',
    );
    $fichiers = fichiersParId([...array_column($tps, 'fichier_id'), ...array_column($rendus, 'fichier_id')]);
    return array_map(fn (array $t) => [
        'tp' => tpJson($t, $fichiers),
        'rendu' => isset($rendus[$t['id']]) ? renduJson($rendus[$t['id']], $fichiers) : null,
    ], $tps);
}

function mesTravaux(): array
{
    $u = exigerRole('stagiaire', 'formateur');
    return $u['role'] === 'stagiaire' ? travauxStagiaire($u) : tpsFormateur($u);
}

function mesSupports(): array
{
    $u = exigerRole('stagiaire', 'formateur');
    $supports = $u['role'] === 'stagiaire'
        ? requete('SELECT * FROM supports WHERE groupe_id = ? ORDER BY publie_le DESC', [$u['groupe_id']])
        : requete('SELECT * FROM supports WHERE formateur_id = ? ORDER BY publie_le DESC', [$u['id']]);
    $fichiers = fichiersParId(array_column($supports, 'fichier_id'));
    return array_map(fn (array $s) => supportJson($s, $fichiers), $supports);
}

/**
 * La séance publiée, si ce formateur l'anime et enseigne ce module à ce
 * groupe.
 */
function seanceAutorisee(array $u, string $seanceId): array
{
    $s = requete(
        'SELECT pub_groupe_id, pub_module FROM seances WHERE id = ? AND pub_debut IS NOT NULL AND pub_formateur = ?',
        [$seanceId, $u['nom']]
    )[0] ?? null;
    if ($s && requete(
        'SELECT 1 FROM affectations WHERE utilisateur_id = ? AND groupe_id = ? AND module = ?',
        [$u['id'], $s['pub_groupe_id'], $s['pub_module']]
    )) {
        return ['groupe' => $s['pub_groupe_id'], 'module' => $s['pub_module']];
    }
    throw Refus::un('Vous n’êtes pas affecté à ce groupe pour ce module.', null, 403);
}

/** Le fichier envoyé dans le champ [$champ], vérifié, ou null s'il n'y en a pas. */
function fichierRecu(string $champ): ?array
{
    $f = $_FILES[$champ] ?? null;
    if ($f === null || $f['error'] === UPLOAD_ERR_NO_FILE) {
        return null;
    }
    if (in_array($f['error'], [UPLOAD_ERR_INI_SIZE, UPLOAD_ERR_FORM_SIZE], true) || $f['size'] > TAILLE_MAX_FICHIER) {
        throw Refus::un('Ce fichier dépasse 20 Mo. Choisissez un fichier plus léger.', 'fichier', 413);
    }
    if ($f['error'] !== UPLOAD_ERR_OK || !is_uploaded_file($f['tmp_name'])) {
        throw Refus::un('Le fichier n’a pas été reçu en entier : réessayez.', 'fichier', 400);
    }
    if ($f['size'] === 0) {
        throw Refus::un('Ce fichier est vide.', 'fichier');
    }
    $nom = trim(basename(str_replace('\\', '/', (string) $f['name'])));
    return ['tmp' => $f['tmp_name'], 'nom' => mb_substr($nom === '' ? 'fichier' : $nom, 0, 255), 'taille' => (int) $f['size']];
}

/**
 * Range le fichier et l'enregistre dans la transaction en cours. Le chemin
 * est ajouté à [$crees] pour être effacé si la transaction échoue.
 */
function rangerFichier(PDO $pdo, array $recu, array $u, array &$crees): string
{
    $id = nouvelId('fichier');
    $cible = cheminFichier($id);
    if (!move_uploaded_file($recu['tmp'], $cible)) {
        throw new RuntimeException('Fichier impossible à ranger.');
    }
    $crees[] = $cible;
    $mime = (new finfo(FILEINFO_MIME_TYPE))->file($cible) ?: 'application/octet-stream';
    $pdo->prepare(
        'INSERT INTO fichiers (id, nom, taille, type_mime, depose_par, depose_le) VALUES (?, ?, ?, ?, ?, ?)'
    )->execute([$id, $recu['nom'], $recu['taille'], $mime, $u['id'], enSql(maintenant())]);
    return $id;
}

/** Exécute une transaction qui range des fichiers ; en cas d'échec, ils sont effacés. */
function transactionAvecFichiers(callable $action): mixed
{
    $crees = [];
    try {
        return transaction(function (PDO $pdo) use ($action, &$crees) {
            return $action($pdo, $crees);
        });
    } catch (Throwable $e) {
        foreach ($crees as $chemin) {
            @unlink($chemin);
        }
        throw $e;
    }
}

function ajouterSupport(): array
{
    $u = exigerRole('formateur');
    $titre = texte($_POST, 'titre');
    $recu = fichierRecu('fichier');
    $p = [];
    if ($titre === '') {
        $p[] = ['message' => 'Indiquez un titre.', 'champ' => 'titre'];
    } elseif (mb_strlen($titre) > 120) {
        $p[] = ['message' => 'Le titre ne doit pas dépasser 120 caractères.', 'champ' => 'titre'];
    }
    if ($recu === null) {
        $p[] = ['message' => 'Choisissez un fichier.', 'champ' => 'fichier'];
    }
    if ($p) {
        throw new Refus($p);
    }
    $seance = seanceAutorisee($u, texte($_POST, 'seance'));
    return transactionAvecFichiers(function (PDO $pdo, array &$crees) use ($u, $titre, $recu, $seance) {
        $id = nouvelId('support');
        $fichierId = rangerFichier($pdo, $recu, $u, $crees);
        $pdo->prepare(
            'INSERT INTO supports (id, groupe_id, module, seance_id, formateur_id, formateur_nom, titre, fichier_id, publie_le)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)'
        )->execute([
            $id, $seance['groupe'], $seance['module'], texte($_POST, 'seance'), $u['id'], $u['nom'],
            $titre, $fichierId, enSql(maintenant()),
        ]);
        $s = requete('SELECT * FROM supports WHERE id = ?', [$id])[0];
        return supportJson($s, fichiersParId([$fichierId]));
    });
}

function publierTp(): array
{
    $u = exigerRole('formateur');
    $titre = texte($_POST, 'titre');
    $consigne = texte($_POST, 'consigne');
    $echeance = lireDate($_POST['echeance'] ?? null);
    $p = [];
    if ($titre === '') {
        $p[] = ['message' => 'Indiquez un titre.', 'champ' => 'titre'];
    } elseif (mb_strlen($titre) > 120) {
        $p[] = ['message' => 'Le titre ne doit pas dépasser 120 caractères.', 'champ' => 'titre'];
    }
    if ($consigne === '') {
        $p[] = ['message' => 'Rédigez la consigne.', 'champ' => 'consigne'];
    }
    if ($echeance === null) {
        $p[] = ['message' => 'Choisissez une échéance.', 'champ' => 'echeance'];
    } elseif ($echeance <= maintenant()) {
        $p[] = ['message' => 'L’échéance doit être à venir.', 'champ' => 'echeance'];
    }
    if ($p) {
        throw new Refus($p);
    }
    $recu = fichierRecu('fichier');
    $seanceId = texte($_POST, 'seance');
    $seance = seanceAutorisee($u, $seanceId);
    return transactionAvecFichiers(function (PDO $pdo, array &$crees) use ($u, $titre, $consigne, $echeance, $recu, $seance, $seanceId) {
        $id = nouvelId('tp');
        $fichierId = $recu === null ? null : rangerFichier($pdo, $recu, $u, $crees);
        $pdo->prepare(
            'INSERT INTO tps (id, groupe_id, module, seance_id, formateur_id, formateur_nom, titre, consigne,
                              echeance, publie_le, fichier_id)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)'
        )->execute([
            $id, $seance['groupe'], $seance['module'], $seanceId, $u['id'], $u['nom'], $titre, $consigne,
            enSql($echeance), enSql(maintenant()), $fichierId,
        ]);
        $t = requete('SELECT * FROM tps WHERE id = ?', [$id])[0];
        return tpJson($t, fichiersParId([$fichierId]));
    });
}

/** Dépose ou remplace le rendu du stagiaire pour ce TP. */
function deposerRendu(string $tpId): array
{
    $u = exigerRole('stagiaire');
    $tp = requete('SELECT id, groupe_id FROM tps WHERE id = ?', [$tpId])[0] ?? null;
    if ($tp === null || $tp['groupe_id'] !== $u['groupe_id']) {
        throw Refus::un('Ce TP n’est pas destiné à votre groupe.', null, 403);
    }
    $recu = fichierRecu('fichier') ?? throw Refus::un('Choisissez un fichier.', 'fichier');
    $ancienChemin = null;
    $rendu = transactionAvecFichiers(function (PDO $pdo, array &$crees) use ($u, $tpId, $recu, &$ancienChemin) {
        $q = $pdo->prepare('SELECT * FROM rendus WHERE tp_id = ? AND stagiaire_id = ? FOR UPDATE');
        $q->execute([$tpId, $u['id']]);
        $ancien = $q->fetch();
        $fichierId = rangerFichier($pdo, $recu, $u, $crees);
        $id = nouvelId('rendu');
        if ($ancien) {
            $pdo->prepare('UPDATE rendus SET id = ?, fichier_id = ?, depose_le = ? WHERE tp_id = ? AND stagiaire_id = ?')
                ->execute([$id, $fichierId, enSql(maintenant()), $tpId, $u['id']]);
            $pdo->prepare('DELETE FROM fichiers WHERE id = ?')->execute([$ancien['fichier_id']]);
            $ancienChemin = cheminFichier($ancien['fichier_id']);
        } else {
            $pdo->prepare(
                'INSERT INTO rendus (id, tp_id, stagiaire_id, stagiaire_nom, fichier_id, depose_le) VALUES (?, ?, ?, ?, ?, ?)'
            )->execute([$id, $tpId, $u['id'], $u['nom'], $fichierId, enSql(maintenant())]);
        }
        $r = requete('SELECT * FROM rendus WHERE id = ?', [$id])[0];
        return renduJson($r, fichiersParId([$fichierId]));
    });
    if ($ancienChemin !== null) {
        @unlink($ancienChemin);
    }
    return $rendu;
}

/** Un stagiaire, ou le formateur, a-t-il le droit de lire ce fichier ? */
function peutLireFichier(array $u, string $fichierId): bool
{
    // Support ou énoncé de TP : le groupe destinataire et le formateur auteur.
    foreach (['supports', 'tps'] as $table) {
        foreach (requete("SELECT groupe_id, formateur_id FROM $table WHERE fichier_id = ?", [$fichierId]) as $l) {
            if (($u['role'] === 'stagiaire' && $l['groupe_id'] === $u['groupe_id'])
                || ($u['role'] === 'formateur' && $l['formateur_id'] === $u['id'])) {
                return true;
            }
        }
    }
    // Rendu : son auteur et le formateur du TP.
    foreach (requete(
        'SELECT r.stagiaire_id, t.formateur_id FROM rendus r JOIN tps t ON t.id = r.tp_id WHERE r.fichier_id = ?',
        [$fichierId]
    ) as $l) {
        if ($l['stagiaire_id'] === $u['id'] || $l['formateur_id'] === $u['id']) {
            return true;
        }
    }
    return false;
}

function envoyerFichier(string $fichierId): void
{
    $u = utilisateurCourant();
    $f = fichiersParId([$fichierId])[$fichierId] ?? null;
    if ($f === null || !peutLireFichier($u, $fichierId)) {
        // Même réponse que le fichier existe ou non : rien n'est révélé.
        throw new ErreurHttp(403, 'Vous n’avez pas accès à ce fichier.');
    }
    $chemin = cheminFichier($fichierId);
    if (!is_file($chemin)) {
        throw new ErreurHttp(404, 'Ce fichier n’est plus disponible sur le serveur.');
    }
    $ascii = preg_replace('/[^A-Za-z0-9._-]/', '_', $f['nom']);
    header('Content-Type: ' . $f['type_mime']);
    header('Content-Length: ' . filesize($chemin));
    header("Content-Disposition: attachment; filename=\"$ascii\"; filename*=UTF-8''" . rawurlencode($f['nom']));
    header('Cache-Control: private, no-store');
    header('X-Content-Type-Options: nosniff');
    readfile($chemin);
}
