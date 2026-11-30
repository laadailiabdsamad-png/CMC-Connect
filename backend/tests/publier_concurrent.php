<?php

declare(strict_types=1);

// Utilisé par tests_api.php : publie une séance au moment donné, depuis un
// processus PHP à part, comme une requête d'un second chef.
//   php publier_concurrent.php <jeton> <séance> <instant microtime>

[, $jeton, $seanceId, $top] = $argv;
$_SERVER['HTTP_AUTHORIZATION'] = "Bearer $jeton";
require __DIR__ . '/../src/noyau.php';
require __DIR__ . '/../src/comptes.php';
require __DIR__ . '/../src/planning.php';

bdd();
utilisateurCourant();
time_sleep_until((float) $top);
try {
    $s = publier($seanceId);
    echo "publiée {$s['id']} en {$s['publiee']['salle']}\n";
} catch (Refus $r) {
    echo 'refusée : ' . $r->getMessage() . "\n";
}
