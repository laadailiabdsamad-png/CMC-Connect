<?php

declare(strict_types=1);

// Tests de l'API, par HTTP, sur la base cmc_connect_test (jamais la base de
// démonstration). L'API doit tourner sur cette base :
//
//   powershell -File backend\windows\demarrer-api.ps1 -Port 8001 -Hote 127.0.0.1 -Base cmc_connect_test
//   powershell -File backend\windows\tester-api.ps1
//
// Chaque série repart d'une base de test vidée de ses TP, rendus et demandes,
// avec le planning de démonstration remis à zéro.

putenv('CMC_BDD=cmc_connect_test');
require __DIR__ . '/../src/noyau.php';
require __DIR__ . '/../src/demo.php';

define('OPTIONS_PHP', ['-n', '-d', 'extension_dir=' . dirname(PHP_BINARY) . '/ext', '-d', 'extension=pdo_mysql', '-d', 'extension=mbstring']);
$URL = rtrim($argv[1] ?? 'http://127.0.0.1:8001', '/') . '/api';
$reussis = 0;
$echecs = [];

function verifier(bool $condition, string $quoi): void
{
    global $reussis, $echecs;
    if ($condition) {
        $reussis++;
        echo "  ok  $quoi\n";
    } else {
        $echecs[] = $quoi;
        echo "  ÉCHEC  $quoi\n";
    }
}

/** @return array{int, mixed, string} statut, JSON décodé, corps brut */
function http(string $methode, string $chemin, ?string $jeton = null, mixed $json = null, ?array $multipart = null): array
{
    global $URL;
    $entetes = [];
    $corps = null;
    if ($jeton !== null) {
        $entetes[] = "Authorization: Bearer $jeton";
    }
    if ($json !== null) {
        $entetes[] = 'Content-Type: application/json';
        $corps = json_encode($json, JSON_UNESCAPED_UNICODE);
    }
    if ($multipart !== null) {
        $limite = 'cmc' . bin2hex(random_bytes(8));
        $entetes[] = "Content-Type: multipart/form-data; boundary=$limite";
        $corps = '';
        foreach ($multipart as $nom => $valeur) {
            $corps .= "--$limite\r\n";
            if (is_array($valeur)) {
                [$fichier, $contenu] = $valeur;
                $corps .= "Content-Disposition: form-data; name=\"$nom\"; filename=\"$fichier\"\r\n"
                    . "Content-Type: application/octet-stream\r\n\r\n$contenu\r\n";
            } else {
                $corps .= "Content-Disposition: form-data; name=\"$nom\"\r\n\r\n$valeur\r\n";
            }
        }
        $corps .= "--$limite--\r\n";
    }
    $contexte = stream_context_create(['http' => [
        'method' => $methode,
        'header' => implode("\r\n", $entetes),
        'content' => $corps ?? '',
        'ignore_errors' => true,
        'timeout' => 20,
    ]]);
    $brut = file_get_contents($URL . $chemin, false, $contexte);
    preg_match('#HTTP/\S+ (\d{3})#', $http_response_header[0] ?? '', $m);
    return [(int) ($m[1] ?? 0), json_decode((string) $brut, true), (string) $brut];
}

function connecter(string $identifiant): string
{
    [$statut, $j] = http('POST', '/connexion', null, ['identifiant' => $identifiant, 'motDePasse' => config()['mot_de_passe_demo']]);
    if ($statut !== 200) {
        throw new RuntimeException("Connexion impossible pour $identifiant ($statut)");
    }
    return $j['jeton'];
}

function messages(mixed $j): array
{
    return array_column($j['problemes'] ?? [], 'message');
}

function seanceDe(array $liste, string $id): ?array
{
    foreach ($liste as $s) {
        if ($s['id'] === $id) {
            return $s;
        }
    }
    return null;
}

// --- Préparation de la base de test ---------------------------------------
$pdo = bdd();
if (config()['bdd']['base'] !== 'cmc_connect_test') {
    exit("Refusé : ces tests n'utilisent que cmc_connect_test.\n");
}
appliquerMigrations($pdo, fn () => null);
foreach (['rendus', 'tps', 'supports', 'fichiers', 'etapes_demande', 'demandes', 'sessions'] as $table) {
    $pdo->exec("DELETE FROM $table");
}
$pdo->exec("DELETE FROM seances WHERE id NOT LIKE 'demo-%'");
initialiserDemo($pdo, config()['mot_de_passe_demo'], true, fn () => null);
foreach (glob(config()['stockage'] . '/*') ?: [] as $f) {
    @unlink($f);
}
[$statut, $sante] = http('GET', '/sante');
if ($statut !== 200 || ($sante['base'] ?? '') !== 'cmc_connect_test') {
    exit("L'API de test ne répond pas sur $URL avec la base cmc_connect_test.\n");
}
$demo1 = $pdo->query("SELECT pub_debut FROM seances WHERE id = 'demo-1'")->fetchColumn();
$jour0 = substr($demo1, 0, 10);
$jour3 = ajouterJoursOuvres(new DateTimeImmutable($jour0), 3)->format('Y-m-d');

$chef = connecter('chef.digital');
$ines = connecter('ines');
$yassine = connecter('yassine');
$amrani = connecter('amrani');
$gestion = connecter('scolarite');

echo "Planning : B12 → B08\n";
[, $semaine] = http('GET', "/pole/semaine?groupe=dev-201&lundi={$jour0}T00:00:00", $chef);
$s1 = seanceDe($semaine, 'demo-1');
verifier($s1['publiee']['salle'] === 'B12' && $s1['brouillon'] === null, 'demo-1 publiée en B12 au départ');
$details = [...$s1['publiee'], 'salle' => 'B08'];
[$statut, $brouillon] = http('PUT', '/pole/seances/demo-1', $chef, $details);
verifier($statut === 200 && $brouillon['brouillon']['salle'] === 'B08' && $brouillon['publiee']['salle'] === 'B12', 'brouillon B08 enregistré, version publiée B12 intacte');
[, $vues] = http('GET', '/seances', $ines);
verifier(seanceDe($vues, 'demo-1')['salle'] === 'B12', 'Inès voit encore B12 tant que ce n’est pas publié');
[$statut, $publiee] = http('POST', '/pole/seances/demo-1/publier', $chef);
verifier($statut === 201 && $publiee['publiee']['salle'] === 'B08' && $publiee['brouillon'] === null, 'publication acceptée');
[, $vues] = http('GET', '/seances', $ines);
$v = seanceDe($vues, 'demo-1');
verifier($v['salle'] === 'B08' && $v['ancienneSalle'] === 'B12', 'Inès voit B08 (ancienne salle B12) après actualisation');
[, $vues] = http('GET', '/seances', $amrani);
verifier(seanceDe($vues, 'demo-1')['salle'] === 'B08', 'M. Amrani voit B08');
[, $vues] = http('GET', '/seances', $yassine);
verifier(seanceDe($vues, 'demo-1') === null, 'Yassine ne voit pas la séance de DEV 201');

echo "Planning : conflits contrôlés par le serveur\n";
$conflit = ['groupe' => 'dev-101', 'module' => 'Développement mobile', 'formateur' => 'M. Amrani', 'salle' => 'B08',
    'debut' => "{$jour0}T11:00:00", 'fin' => "{$jour0}T13:00:00"];
[$statut, $b] = http('POST', '/pole/seances', $chef, $conflit);
verifier($statut === 201 && $b['publiee'] === null, 'un brouillon en conflit peut être enregistré');
[$statut, $refus] = http('POST', "/pole/seances/{$b['id']}/publier", $chef);
$nb = NBSP;
verifier($statut === 409
    && in_array("Salle B08 déjà réservée de 10{$nb}h à 12{$nb}h (groupe DEV 201).", messages($refus), true)
    && in_array("M. Amrani a déjà cours de 10{$nb}h à 12{$nb}h (groupe DEV 201).", messages($refus), true), 'salle et formateur en conflit : publication refusée, message précis');
[, $groupe] = http('POST', '/pole/seances', $chef, [...$conflit, 'groupe' => 'dev-201', 'formateur' => 'Mme Tazi', 'salle' => 'A02']);
[$statut, $refus] = http('POST', "/pole/seances/{$groupe['id']}/publier", $chef);
verifier($statut === 409 && in_array("Le groupe DEV 201 a déjà une séance de 10{$nb}h à 12{$nb}h (Développement mobile).", messages($refus), true), 'groupe déjà en cours : refusé');
[, $apres] = http('POST', '/pole/seances', $chef, [...$conflit, 'formateur' => 'Mme Tazi', 'debut' => "{$jour0}T12:00:00", 'fin' => "{$jour0}T14:00:00"]);
[$statut] = http('POST', "/pole/seances/{$apres['id']}/publier", $chef);
verifier($statut === 201, 'B08 de 12 h à 14 h, juste après 10 h – 12 h : accepté');
[$statut] = http('PUT', '/pole/seances/demo-9', $chef, ['groupe' => 'ge-102', 'module' => 'Bureautique', 'formateur' => 'M. Chraibi', 'salle' => 'A04', 'debut' => "{$jour3}T10:00:00", 'fin' => "{$jour3}T12:00:00"]);
verifier($statut === 403, 'le chef Digital ne peut pas modifier un groupe du pôle Gestion');
[$statut] = http('GET', '/pole', $ines);
verifier($statut === 403, 'un stagiaire n’a pas accès à l’espace chef');
[$statut] = http('POST', '/pole/seances/demo-1/publier', $amrani);
verifier($statut === 403, 'un formateur ne peut pas publier');

echo "Planning : deux chefs publient en même temps la même salle\n";
$jetonChef2 = connecter('chef.digital');
[, $a] = http('POST', '/pole/seances', $chef, ['groupe' => 'dev-101', 'module' => 'Bases de données', 'formateur' => 'M. Berrada', 'salle' => 'A02', 'debut' => "{$jour3}T10:00:00", 'fin' => "{$jour3}T12:00:00"]);
[, $b] = http('POST', '/pole/seances', $jetonChef2, ['groupe' => 'id-102', 'module' => 'Réseaux informatiques', 'formateur' => 'Mme Idrissi', 'salle' => 'A02', 'debut' => "{$jour3}T11:00:00", 'fin' => "{$jour3}T13:00:00"]);
// Deux processus PHP distincts publient au même instant, directement sur
// MySQL, avec une pause entre contrôle et écriture.
$top = microtime(true) + 1.5;
$processus = [];
foreach ([[$chef, $a['id']], [$jetonChef2, $b['id']]] as $i => [$jeton, $id]) {
    $env = [...getenv(), 'CMC_BDD' => 'cmc_connect_test', 'CMC_PAUSE_PUBLICATION_MS' => '700'];
    $processus[$i] = proc_open(
        [PHP_BINARY, ...OPTIONS_PHP,
            __DIR__ . '/publier_concurrent.php', $jeton, $id, (string) $top],
        [1 => ['pipe', 'w'], 2 => ['pipe', 'w']],
        $tubes[$i],
        null,
        $env,
    );
}
$resultats = [];
foreach ($processus as $i => $p) {
    $resultats[] = trim(stream_get_contents($tubes[$i][1]) . stream_get_contents($tubes[$i][2]));
    proc_close($p);
}
sort($resultats);
echo '    ' . implode("\n    ", $resultats) . "\n";
verifier(count(array_filter($resultats, fn ($r) => str_starts_with($r, 'publiée'))) === 1
    && count(array_filter($resultats, fn ($r) => str_contains($r, 'Salle A02 déjà réservée'))) === 1, 'une seule publication réussit, l’autre reçoit le conflit de salle');
$nbA02 = (int) $pdo->query("SELECT COUNT(*) FROM seances WHERE pub_salle = 'A02' AND DATE(pub_debut) = '$jour3'")->fetchColumn();
verifier($nbA02 === 1, 'une seule réservation de A02 en base');

echo "TP, supports et rendus\n";
[$statut, $tp] = http('POST', '/tps', $amrani, multipart: [
    'seance' => 'demo-1', 'titre' => 'TP 1 · Liste de tâches', 'consigne' => 'Créer une liste de tâches avec Flutter.',
    'echeance' => "{$jour3}T18:00:00", 'fichier' => ['enonce.txt', "Énoncé du TP 1\n"],
]);
verifier($statut === 201 && $tp['groupe'] === 'dev-201' && $tp['module'] === 'Développement mobile' && $tp['piece']['nom'] === 'enonce.txt', 'M. Amrani publie un TP pour DEV 201 (groupe et module tirés de la séance)');
[$statut, $support] = http('POST', '/supports', $amrani, multipart: ['seance' => 'demo-1', 'titre' => 'Cours 1', 'fichier' => ['cours.pdf', '%PDF-1.4 support']]);
verifier($statut === 201, 'M. Amrani ajoute un support');
[$statut] = http('POST', '/tps', $amrani, multipart: ['seance' => 'demo-9', 'titre' => 'Hors affectation', 'consigne' => 'x', 'echeance' => "{$jour3}T18:00:00"]);
verifier($statut === 403, 'TP refusé pour une séance qu’il n’anime pas (GE 102)');
[$statut, $refus] = http('POST', '/tps', $amrani, multipart: ['seance' => 'demo-1', 'titre' => '', 'consigne' => '', 'echeance' => '2020-01-01T08:00:00']);
verifier($statut === 422 && count(messages($refus)) === 3, 'TP incomplet : titre, consigne et échéance signalés');
[, $travaux] = http('GET', '/tps', $ines);
verifier(count($travaux) === 1 && $travaux[0]['tp']['id'] === $tp['id'] && $travaux[0]['rendu'] === null, 'Inès voit le TP, sans rendu');
[, $supports] = http('GET', '/supports', $ines);
verifier(($supports[0]['piece']['chemin'] ?? '') === "/api/fichiers/{$support['piece']['id']}", 'Inès voit le support du formateur');
[$statut, , $contenu] = http('GET', "/fichiers/{$support['piece']['id']}", $ines);
verifier($statut === 200 && $contenu === '%PDF-1.4 support', 'Inès télécharge le support');
[$statut] = http('GET', "/fichiers/{$support['piece']['id']}", $yassine);
verifier($statut === 403, 'Yassine ne peut pas télécharger le support de DEV 201');
[$statut] = http('GET', "/fichiers/{$support['piece']['id']}");
verifier($statut === 401, 'sans session, aucun fichier');
[, $travaux] = http('GET', '/tps', $yassine);
verifier($travaux === [], 'Yassine ne voit aucun TP');
[$statut] = http('POST', "/tps/{$tp['id']}/rendu", $yassine, multipart: ['fichier' => ['intrus.txt', 'x']]);
verifier($statut === 403, 'Yassine ne peut pas rendre un TP de DEV 201');
[$statut, $rendu] = http('POST', "/tps/{$tp['id']}/rendu", $ines, multipart: ['fichier' => ['reponse-ines.txt', 'Ma réponse v1']]);
verifier($statut === 201 && $rendu['stagiaireNom'] === 'Inès', 'Inès dépose sa réponse');
[, $suivis] = http('GET', '/tps', $amrani);
$r = $suivis[0]['rendus'][0] ?? null;
verifier($r !== null && $r['stagiaireNom'] === 'Inès' && $r['piece']['nom'] === 'reponse-ines.txt', 'M. Amrani voit le rendu d’Inès, nom et date');
[$statut, , $contenu] = http('GET', "/fichiers/{$r['piece']['id']}", $amrani);
verifier($statut === 200 && $contenu === 'Ma réponse v1', 'M. Amrani ouvre le fichier rendu');
[$statut] = http('GET', "/fichiers/{$r['piece']['id']}", $yassine);
verifier($statut === 403, 'Yassine ne peut pas ouvrir le rendu d’Inès');
[$statut, $v2] = http('POST', "/tps/{$tp['id']}/rendu", $ines, multipart: ['fichier' => ['reponse-v2.txt', 'Ma réponse v2']]);
[, $suivis] = http('GET', '/tps', $amrani);
verifier($statut === 201 && count($suivis[0]['rendus']) === 1 && $suivis[0]['rendus'][0]['piece']['nom'] === 'reponse-v2.txt', 'un nouveau dépôt remplace le précédent');
verifier(!is_file(config()['stockage'] . '/' . $r['piece']['id']), 'l’ancien fichier rendu est effacé du serveur');
[$statut] = http('POST', "/tps/{$tp['id']}/rendu", $ines, multipart: ['fichier' => ['vide.txt', '']]);
verifier($statut === 422, 'fichier vide refusé');

echo "Attestation de scolarité\n";
$envois = [];
$processus = [];
for ($i = 0; $i < 2; $i++) {
    // Deux envois simultanés, par deux processus.
    $processus[] = proc_open(
        [PHP_BINARY, '-n', '-r', 'echo file_get_contents($argv[1], false, stream_context_create(["http" => ["method" => "POST", "header" => "Authorization: Bearer $argv[2]\r\nContent-Type: application/json", "content" => "{\"type\":\"attestationScolarite\"}", "ignore_errors" => true]]));', "$URL/demandes", $ines],
        [1 => ['pipe', 'w']],
        $t,
    );
    $envois[] = $t;
}
$ids = [];
foreach ($processus as $i => $p) {
    $ids[] = json_decode(stream_get_contents($envois[$i][1]), true)['id'] ?? null;
    proc_close($p);
}
verifier($ids[0] !== null && $ids[0] === $ids[1], 'deux envois simultanés : une seule demande');
[, $toutes] = http('GET', '/demandes', $gestion);
verifier(count($toutes) === 1 && $toutes[0]['historique'][0]['etat'] === 'recue', 'le gestionnaire voit une demande « Reçue »');
$id = $toutes[0]['id'];
[$statut, $refus] = http('POST', "/demandes/$id/prete", $gestion, ['lieu' => 'Bureau de la scolarité']);
verifier($statut === 409 && messages($refus) === ['Cette demande est déjà « Reçue ». Actualisez la liste.'], 'pas de « Prête » avant le traitement');
[$statut] = http('POST', "/demandes/$id/traitement", $ines);
verifier($statut === 403, 'Inès ne peut pas changer l’état de sa demande');
[$statut] = http('POST', "/demandes/$id/traitement", $gestion);
verifier($statut === 201, 'traitement commencé');
[$statut, $refus] = http('POST', "/demandes/$id/prete", $gestion, ['lieu' => '  ']);
verifier($statut === 422 && messages($refus) === ['Indiquez le lieu de retrait.'], 'lieu obligatoire');
[$statut] = http('POST', "/demandes/$id/prete", $gestion, ['lieu' => 'Bureau de la scolarité']);
verifier($statut === 201, 'marquée prête au retrait');
[, $miennes] = http('GET', '/demandes', $ines);
$h = $miennes[0]['historique'] ?? [];
verifier(count($miennes) === 1 && array_column($h, 'etat') === ['recue', 'enTraitement', 'prete'] && $h[2]['lieu'] === 'Bureau de la scolarité', 'Inès retrouve l’état, le lieu et les trois étapes datées');
[, $siennes] = http('GET', '/demandes', $yassine);
verifier($siennes === [], 'Yassine ne voit aucune demande d’Inès');
[$statut, $y] = http('POST', '/demandes', $yassine, ['type' => 'attestationScolarite']);
[, $siennes] = http('GET', '/demandes', $yassine);
verifier($statut === 201 && count($siennes) === 1 && $siennes[0]['stagiaireNom'] === 'Yassine', 'Yassine ne voit que sa propre demande');

echo "Initialisation relancée\n";
initialiserDemo($pdo, config()['mot_de_passe_demo'], false, fn () => null);
$compte = fn (string $t) => (int) $pdo->query("SELECT COUNT(*) FROM $t")->fetchColumn();
verifier($compte('utilisateurs') === 5 && $compte('tps') === 1 && $compte('rendus') === 1 && $compte('demandes') === 2, 'aucun compte dupliqué, TP, rendus et demandes conservés');
[, $vues] = http('GET', '/seances', $ines);
verifier(seanceDe($vues, 'demo-1')['salle'] === 'B08', 'le planning publié est conservé');

echo "Session\n";
[$statut] = http('POST', '/deconnexion', $yassine);
[$statut2] = http('GET', '/moi', $yassine);
verifier($statut === 201 && $statut2 === 401, 'après déconnexion, le jeton ne sert plus');

echo "\n$reussis vérifications réussies, " . count($echecs) . " échec(s).\n";
exit($echecs ? 1 : 0);
