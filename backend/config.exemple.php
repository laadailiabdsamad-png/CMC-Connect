<?php

// Modèle de configuration de l'API. Le script windows\preparer-mysql.ps1 le
// recopie dans config.local.php (ignoré par Git) avec le vrai mot de passe.
// Les identifiants MySQL ne quittent donc jamais le serveur.

return [
    'bdd' => [
        'hote' => '127.0.0.1',
        'port' => 3306,
        // CMC_BDD permet aux tests d'utiliser cmc_connect_test.
        'base' => getenv('CMC_BDD') ?: 'cmc_connect_demo',
        'utilisateur' => 'cmc_api',
        'mot_de_passe' => 'a-remplacer',
    ],
    // Pièces jointes, supports et rendus : hors du dossier public.
    'stockage' => __DIR__ . '/stockage/' . (getenv('CMC_BDD') ?: 'cmc_connect_demo'),
    'fuseau' => 'Africa/Casablanca',
    // Mot de passe commun des comptes de démonstration (voir README).
    'mot_de_passe_demo' => 'cmc2026',
    'duree_session_jours' => 30,
];
