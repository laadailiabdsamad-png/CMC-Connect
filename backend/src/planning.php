<?php

declare(strict_types=1);

/**
 * Planning : mêmes règles que dans l'application (droits du chef sur son
 * pôle, horaires, conflits de salle, de formateur et de groupe), appliquées
 * ici sur la base commune.
 */

function detailsJson(array $l, string $p): ?array
{
    if ($l[$p . 'debut'] === null) {
        return null;
    }
    return [
        'groupe' => $l[$p . 'groupe_id'],
        'module' => $l[$p . 'module'],
        'formateur' => $l[$p . 'formateur'],
        'salle' => $l[$p . 'salle'],
        'debut' => enIso($l[$p . 'debut']),
        'fin' => enIso($l[$p . 'fin']),
    ];
}

function seancePlanifieeJson(array $l): array
{
    return [
        'id' => $l['id'],
        'publiee' => detailsJson($l, 'pub_'),
        'brouillon' => detailsJson($l, 'br_'),
        'sallePrecedente' => $l['salle_precedente'],
    ];
}

/** Séances publiées, telles que le groupe et le formateur les voient. */
function seancesPubliees(string $colonne, string $valeur): array
{
    $q = bdd()->prepare(
        "SELECT s.*, g.code FROM seances s JOIN groupes g ON g.id = s.pub_groupe_id
         WHERE s.pub_debut IS NOT NULL AND s.$colonne = ? ORDER BY s.pub_debut"
    );
    $q->execute([$valeur]);
    return array_map(fn (array $l) => [
        'id' => $l['id'],
        'module' => $l['pub_module'],
        'formateur' => $l['pub_formateur'],
        'debut' => enIso($l['pub_debut']),
        'fin' => enIso($l['pub_fin']),
        'salle' => $l['pub_salle'],
        'ancienneSalle' => $l['salle_precedente'],
        'groupeId' => $l['pub_groupe_id'],
        'groupe' => $l['code'],
    ], $q->fetchAll());
}

function mesSeances(): array
{
    $u = exigerRole('stagiaire', 'formateur');
    return $u['role'] === 'stagiaire'
        ? seancesPubliees('pub_groupe_id', $u['groupe_id'])
        : seancesPubliees('pub_formateur', $u['nom']);
}

function espacePole(): array
{
    $chef = exigerRole('chef');
    $pdo = bdd();
    $groupes = $pdo->prepare('SELECT id, code, filiere, annee, pole_id AS poleId FROM groupes WHERE pole_id = ? ORDER BY ordre, code');
    $groupes->execute([$chef['pole_id']]);
    $modules = $pdo->prepare('SELECT nom FROM modules WHERE pole_id = ? ORDER BY nom');
    $modules->execute([$chef['pole_id']]);
    return [
        'groupes' => $groupes->fetchAll(),
        'modules' => $modules->fetchAll(PDO::FETCH_COLUMN),
        'formateurs' => $pdo->query('SELECT nom FROM formateurs ORDER BY nom')->fetchAll(PDO::FETCH_COLUMN),
        'salles' => $pdo->query('SELECT nom FROM salles ORDER BY nom')->fetchAll(PDO::FETCH_COLUMN),
    ];
}

function groupeDuPole(array $chef, ?string $groupeId): array
{
    $q = bdd()->prepare('SELECT id, code, pole_id FROM groupes WHERE id = ?');
    $q->execute([$groupeId]);
    $g = $q->fetch();
    if (!$g || $g['pole_id'] !== $chef['pole_id']) {
        throw new Refus([['message' => 'Ce groupe ne fait pas partie de votre pôle.', 'champ' => 'groupe']], 403);
    }
    return $g;
}

function semaine(string $groupeId, string $lundi): array
{
    $chef = exigerRole('chef');
    groupeDuPole($chef, $groupeId);
    $debut = lireDate($lundi) ?? throw new ErreurHttp(400, 'Semaine illisible.');
    $debut = $debut->setTime(0, 0);
    $q = bdd()->prepare(
        'SELECT * FROM seances
         WHERE COALESCE(br_groupe_id, pub_groupe_id) = ?
           AND COALESCE(br_debut, pub_debut) >= ? AND COALESCE(br_debut, pub_debut) < ?
         ORDER BY COALESCE(br_debut, pub_debut)'
    );
    $q->execute([$groupeId, enSql($debut), enSql($debut->modify('+7 days'))]);
    return array_map('seancePlanifieeJson', $q->fetchAll());
}

/** Règles d'horaire, identiques à verifierHoraires côté application. */
function verifierHoraires(DateTimeImmutable $debut, DateTimeImmutable $fin): array
{
    $d = (int) $debut->format('G') * 60 + (int) $debut->format('i');
    $f = $debut->format('Y-m-d') === $fin->format('Y-m-d')
        ? (int) $fin->format('G') * 60 + (int) $fin->format('i')
        : 24 * 60;
    $p = [];
    if ($debut->format('N') === '7') {
        $p[] = ['message' => 'Le dimanche n’est pas un jour de cours.', 'champ' => 'date'];
    }
    if ($f <= $d) {
        $p[] = ['message' => 'L’heure de fin doit être après l’heure de début.', 'champ' => 'fin'];
    } elseif ($f - $d < 30) {
        $p[] = ['message' => 'Une séance dure au moins 30 minutes.', 'champ' => 'fin'];
    }
    if ($d < 8 * 60) {
        $p[] = ['message' => 'Les séances commencent à 8 h au plus tôt.', 'champ' => 'debut'];
    }
    if ($f > 20 * 60) {
        $p[] = ['message' => 'Les séances se terminent à 20 h au plus tard.', 'champ' => 'fin'];
    }
    return $p;
}

/** Détails envoyés par le formulaire, vérifiés. */
function lireDetails(array $chef, array $corps): array
{
    $details = [
        'groupe' => texte($corps, 'groupe'),
        'module' => texte($corps, 'module'),
        'formateur' => texte($corps, 'formateur'),
        'salle' => texte($corps, 'salle'),
        'debut' => lireDate($corps['debut'] ?? null),
        'fin' => lireDate($corps['fin'] ?? null),
    ];
    $p = [];
    $manquants = [
        'groupe' => 'Choisissez un groupe.',
        'module' => 'Choisissez un module.',
        'formateur' => 'Choisissez un formateur.',
        'salle' => 'Choisissez une salle.',
        'debut' => 'Indiquez l’heure de début.',
        'fin' => 'Indiquez l’heure de fin.',
    ];
    foreach ($manquants as $champ => $message) {
        if ($details[$champ] === '' || $details[$champ] === null) {
            $p[] = ['message' => $message, 'champ' => $champ];
        }
    }
    if ($p) {
        throw new Refus($p);
    }
    groupeDuPole($chef, $details['groupe']);
    $pdo = bdd();
    $existe = fn (string $sql, array $v) => (function () use ($pdo, $sql, $v) {
        $q = $pdo->prepare($sql);
        $q->execute($v);
        return $q->fetchColumn() !== false;
    })();
    if (!$existe('SELECT 1 FROM modules WHERE pole_id = ? AND nom = ?', [$chef['pole_id'], $details['module']])) {
        $p[] = ['message' => 'Ce module n’est pas enseigné dans votre pôle.', 'champ' => 'module'];
    }
    if (!$existe('SELECT 1 FROM formateurs WHERE nom = ?', [$details['formateur']])) {
        $p[] = ['message' => 'Formateur inconnu.', 'champ' => 'formateur'];
    }
    if (!$existe('SELECT 1 FROM salles WHERE nom = ?', [$details['salle']])) {
        $p[] = ['message' => 'Salle inconnue.', 'champ' => 'salle'];
    }
    $p = [...$p, ...verifierHoraires($details['debut'], $details['fin'])];
    if ($p) {
        throw new Refus($p);
    }
    return $details;
}

function memesDetails(array $ligne, string $p, array $d): bool
{
    return $ligne[$p . 'debut'] !== null
        && $ligne[$p . 'groupe_id'] === $d['groupe']
        && $ligne[$p . 'module'] === $d['module']
        && $ligne[$p . 'formateur'] === $d['formateur']
        && $ligne[$p . 'salle'] === $d['salle']
        && depuisSql($ligne[$p . 'debut']) == $d['debut']
        && depuisSql($ligne[$p . 'fin']) == $d['fin'];
}

function seanceVerrouillee(PDO $pdo, string $id): array
{
    $q = $pdo->prepare('SELECT * FROM seances WHERE id = ? FOR UPDATE');
    $q->execute([$id]);
    return $q->fetch() ?: throw Refus::un('Cette séance n’existe plus. Actualisez le planning.', null, 409);
}

function lireSeance(PDO $pdo, string $id): array
{
    $q = $pdo->prepare('SELECT * FROM seances WHERE id = ?');
    $q->execute([$id]);
    return seancePlanifieeJson($q->fetch());
}

/** Crée ou met à jour le brouillon. La version publiée ne change pas. */
function enregistrerBrouillon(?string $seanceId, array $corps): array
{
    $chef = exigerRole('chef');
    $d = lireDetails($chef, $corps);
    return transaction(function (PDO $pdo) use ($chef, $d, $seanceId) {
        $valeurs = [
            $d['groupe'], $d['module'], $d['formateur'], $d['salle'],
            enSql($d['debut']), enSql($d['fin']), enSql(maintenant()), $chef['id'],
        ];
        if ($seanceId === null) {
            $id = nouvelId('seance');
            $pdo->prepare(
                'INSERT INTO seances (br_groupe_id, br_module, br_formateur, br_salle, br_debut, br_fin,
                                      modifiee_le, modifiee_par, id)
                 VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)'
            )->execute([...$valeurs, $id]);
            return lireSeance($pdo, $id);
        }
        $seance = seanceVerrouillee($pdo, $seanceId);
        groupeDuPole($chef, $seance['br_groupe_id'] ?? $seance['pub_groupe_id']);
        if (memesDetails($seance, 'pub_', $d)) {
            // Revenir exactement à la version publiée annule la modification.
            $pdo->prepare(
                'UPDATE seances SET br_groupe_id = NULL, br_module = NULL, br_formateur = NULL,
                        br_salle = NULL, br_debut = NULL, br_fin = NULL, modifiee_le = ?, modifiee_par = ?
                 WHERE id = ?'
            )->execute([enSql(maintenant()), $chef['id'], $seanceId]);
        } else {
            $pdo->prepare(
                'UPDATE seances SET br_groupe_id = ?, br_module = ?, br_formateur = ?, br_salle = ?,
                        br_debut = ?, br_fin = ?, modifiee_le = ?, modifiee_par = ?
                 WHERE id = ?'
            )->execute([...$valeurs, $seanceId]);
        }
        return lireSeance($pdo, $seanceId);
    });
}

/** Réservations publiées qui empêchent de publier ces détails. */
function conflits(PDO $pdo, array $l, string $exclure): array
{
    $q = $pdo->prepare(
        'SELECT s.*, g.code FROM seances s JOIN groupes g ON g.id = s.pub_groupe_id
         WHERE s.id <> ? AND s.pub_debut < ? AND ? < s.pub_fin
           AND (s.pub_salle = ? OR s.pub_formateur = ? OR s.pub_groupe_id = ?)
         ORDER BY s.pub_debut'
    );
    $q->execute([$exclure, $l['br_fin'], $l['br_debut'], $l['br_salle'], $l['br_formateur'], $l['br_groupe_id']]);
    $p = [];
    foreach ($q->fetchAll() as $s) {
        $creneau = 'de ' . heureCourte(depuisSql($s['pub_debut'])) . ' à ' . heureCourte(depuisSql($s['pub_fin']));
        if ($s['pub_salle'] === $l['br_salle']) {
            $p[] = ['message' => "Salle {$s['pub_salle']} déjà réservée $creneau (groupe {$s['code']}).", 'champ' => 'salle'];
        }
        if ($s['pub_formateur'] === $l['br_formateur']) {
            $p[] = ['message' => "{$s['pub_formateur']} a déjà cours $creneau (groupe {$s['code']}).", 'champ' => 'formateur'];
        }
        if ($s['pub_groupe_id'] === $l['br_groupe_id']) {
            $p[] = ['message' => "Le groupe {$s['code']} a déjà une séance $creneau ({$s['pub_module']}).", 'champ' => 'debut'];
        }
    }
    return $p;
}

/**
 * Publie le brouillon. Le verrou « planning » fait passer les publications
 * une par une : si deux chefs publient en même temps la même salle, le
 * second voit la réservation du premier et reçoit un refus. En cas de refus
 * ou d'erreur, rien ne change : l'ancienne version publiée reste visible.
 */
function publier(string $seanceId): array
{
    $chef = exigerRole('chef');
    return transaction(function (PDO $pdo) use ($chef, $seanceId) {
        $pdo->query("SELECT nom FROM verrous WHERE nom = 'planning' FOR UPDATE")->fetchAll();
        $s = seanceVerrouillee($pdo, $seanceId);
        if ($s['br_debut'] === null) {
            return seancePlanifieeJson($s);
        }
        groupeDuPole($chef, $s['br_groupe_id']);
        if ($s['pub_groupe_id'] !== null) {
            groupeDuPole($chef, $s['pub_groupe_id']);
        }
        $debut = depuisSql($s['br_debut']);
        $p = verifierHoraires($debut, depuisSql($s['br_fin']));
        if ($debut <= maintenant()) {
            $p[] = ['message' => 'Cette séance a déjà commencé : choisissez un horaire à venir.', 'champ' => 'debut'];
        }
        $p = [...$p, ...conflits($pdo, $s, $seanceId)];
        if ($p) {
            throw new Refus($p, 409);
        }
        // Tests de concurrence uniquement : élargit la fenêtre entre le
        // contrôle et l'écriture pour prouver que le verrou suffit.
        if ($pause = (int) getenv('CMC_PAUSE_PUBLICATION_MS')) {
            usleep($pause * 1000);
        }
        $avant = $s['pub_salle'];
        $precedente = ($avant === null || $avant === $s['br_salle']) ? $s['salle_precedente'] : $avant;
        $pdo->prepare(
            'UPDATE seances SET pub_groupe_id = br_groupe_id, pub_module = br_module,
                    pub_formateur = br_formateur, pub_salle = br_salle, pub_debut = br_debut, pub_fin = br_fin,
                    br_groupe_id = NULL, br_module = NULL, br_formateur = NULL, br_salle = NULL,
                    br_debut = NULL, br_fin = NULL, salle_precedente = ?, modifiee_le = ?, modifiee_par = ?
             WHERE id = ?'
        )->execute([
            $precedente === $s['br_salle'] ? null : $precedente,
            enSql(maintenant()),
            $chef['id'],
            $seanceId,
        ]);
        return lireSeance($pdo, $seanceId);
    });
}
