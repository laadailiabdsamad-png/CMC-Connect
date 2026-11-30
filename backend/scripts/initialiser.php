<?php

declare(strict_types=1);

// Prépare la base : migrations, puis comptes et planning de démonstration.
//
//   php backend/scripts/initialiser.php                 (relançable sans perte)
//   php backend/scripts/initialiser.php --replanifier   (séance d'Inès remise en B12, à partir d'aujourd'hui)
//
// Les TP, supports, rendus et demandes ne sont jamais effacés.

require __DIR__ . '/../src/noyau.php';
require __DIR__ . '/../src/demo.php';

$journal = fn (string $ligne) => print($ligne . PHP_EOL);
$replanifier = in_array('--replanifier', $argv, true);

try {
    $pdo = bdd();
    $journal('Base : ' . config()['bdd']['base']);
    appliquerMigrations($pdo, $journal);
    initialiserDemo($pdo, config()['mot_de_passe_demo'], $replanifier, $journal);
    $journal('Prêt.');
} catch (Throwable $e) {
    fwrite(STDERR, 'Échec : ' . $e->getMessage() . PHP_EOL);
    exit(1);
}
