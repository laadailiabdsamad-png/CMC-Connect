<?php

declare(strict_types=1);

// Point d'entrée unique de l'API. Avec le serveur intégré de PHP :
//   php -S 0.0.0.0:8000 backend/public/index.php
// (voir backend\windows\demarrer-api.ps1).

require __DIR__ . '/../src/noyau.php';
require __DIR__ . '/../src/comptes.php';
require __DIR__ . '/../src/planning.php';
require __DIR__ . '/../src/travaux.php';
require __DIR__ . '/../src/demandes.php';

$methode = $_SERVER['REQUEST_METHOD'];
$chemin = rtrim((string) parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH), '/');
$debut = microtime(true);
$statut = 200;

/** @var list<array{string, string, callable}> $routes */
$routes = [
    ['GET', '#^/api/sante$#', fn () => ['ok' => true, 'base' => config()['bdd']['base'], 'heure' => enIso(enSql(maintenant()))]],
    ['GET', '#^/api/comptes$#', fn () => comptesDemo()],
    ['POST', '#^/api/connexion$#', fn () => connexion(corpsJson())],
    ['GET', '#^/api/moi$#', fn () => compteJson(utilisateurCourant())],
    ['POST', '#^/api/deconnexion$#', function () {
        deconnexion();
        return ['ok' => true];
    }],

    ['GET', '#^/api/seances$#', fn () => mesSeances()],
    ['GET', '#^/api/pole$#', fn () => espacePole()],
    ['GET', '#^/api/pole/semaine$#', fn () => semaine((string) ($_GET['groupe'] ?? ''), (string) ($_GET['lundi'] ?? ''))],
    ['POST', '#^/api/pole/seances$#', fn () => enregistrerBrouillon(null, corpsJson())],
    ['PUT', '#^/api/pole/seances/([\w-]+)$#', fn ($id) => enregistrerBrouillon($id, corpsJson())],
    ['POST', '#^/api/pole/seances/([\w-]+)/publier$#', fn ($id) => publier($id)],

    ['GET', '#^/api/tps$#', fn () => mesTravaux()],
    ['POST', '#^/api/tps$#', fn () => publierTp()],
    ['POST', '#^/api/tps/([\w-]+)/rendu$#', fn ($id) => deposerRendu($id)],
    ['GET', '#^/api/supports$#', fn () => mesSupports()],
    ['POST', '#^/api/supports$#', fn () => ajouterSupport()],
    ['GET', '#^/api/fichiers/([\w-]+)$#', function ($id) {
        envoyerFichier($id);
        return null;
    }],

    ['GET', '#^/api/demandes$#', fn () => listeDemandes()],
    ['POST', '#^/api/demandes$#', fn () => demander(corpsJson())],
    ['POST', '#^/api/demandes/([\w-]+)/traitement$#', fn ($id) => commencerTraitement($id)],
    ['POST', '#^/api/demandes/([\w-]+)/prete$#', fn ($id) => marquerPrete($id, corpsJson())],
];

try {
    config();
    $trouvee = false;
    $traitee = false;
    foreach ($routes as [$m, $motif, $action]) {
        if (preg_match($motif, $chemin, $parametres)) {
            $trouvee = true;
            if ($m !== $methode) {
                continue;
            }
            $resultat = $action(...array_slice($parametres, 1));
            $traitee = true;
            // null : la réponse (un fichier) est déjà envoyée.
            if ($resultat !== null) {
                repondre($statut = $methode === 'POST' && $chemin !== '/api/connexion' ? 201 : 200, $resultat);
            }
            break;
        }
    }
    if (!$traitee) {
        throw new ErreurHttp($trouvee ? 405 : 404, $trouvee ? 'Méthode non autorisée.' : 'Adresse inconnue.');
    }
} catch (Refus $r) {
    repondre($statut = $r->statut, ['erreur' => 'refus', 'problemes' => $r->problemes]);
} catch (ErreurHttp $e) {
    repondre($statut = $e->statut, ['erreur' => 'http', 'message' => $e->getMessage()]);
} catch (Throwable $e) {
    error_log((string) $e);
    repondre($statut = 500, ['erreur' => 'serveur', 'message' => 'Le serveur a rencontré une erreur. Réessayez.']);
}

error_log(sprintf('%s %s → %d (%d ms)', $methode, $chemin, $statut, (microtime(true) - $debut) * 1000));
