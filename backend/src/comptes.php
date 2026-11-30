<?php

declare(strict_types=1);

/**
 * Sessions et comptes. Le serveur retrouve l'utilisateur, son rôle, son
 * groupe et son pôle à partir du jeton : l'application n'envoie jamais son
 * rôle elle-même.
 */

const REQUETE_UTILISATEUR = <<<'SQL'
    SELECT u.id, u.identifiant, u.role, u.nom, u.groupe_id, u.pole_id,
           g.code AS groupe_code, g.filiere, g.annee, pg.nom AS groupe_pole,
           p.nom AS pole_nom
    FROM utilisateurs u
    LEFT JOIN groupes g ON g.id = u.groupe_id
    LEFT JOIN poles pg ON pg.id = g.pole_id
    LEFT JOIN poles p ON p.id = u.pole_id
    SQL;

function compteJson(array $u): array
{
    return match ($u['role']) {
        'stagiaire' => [
            'type' => 'stagiaire',
            'id' => $u['id'],
            'identifiant' => $u['identifiant'],
            'prenom' => $u['nom'],
            'groupeId' => $u['groupe_id'],
            'groupe' => $u['groupe_code'],
            'filiere' => $u['filiere'],
            'annee' => $u['annee'],
            'pole' => $u['groupe_pole'],
        ],
        'chef' => [
            'type' => 'chef',
            'id' => $u['id'],
            'identifiant' => $u['identifiant'],
            'nom' => $u['nom'],
            'poleId' => $u['pole_id'],
            'pole' => $u['pole_nom'],
        ],
        'formateur' => [
            'type' => 'formateur',
            'id' => $u['id'],
            'identifiant' => $u['identifiant'],
            'nom' => $u['nom'],
            'affectations' => affectations($u['id']),
        ],
        'gestionnaire' => [
            'type' => 'gestionnaire',
            'id' => $u['id'],
            'identifiant' => $u['identifiant'],
            'nom' => $u['nom'],
        ],
    };
}

function affectations(string $utilisateurId): array
{
    $q = bdd()->prepare(
        'SELECT groupe_id AS groupeId, module FROM affectations
         WHERE utilisateur_id = ? ORDER BY groupe_id, module'
    );
    $q->execute([$utilisateurId]);
    return $q->fetchAll();
}

/** Comptes de démonstration montrés sur l'écran de choix du profil. */
function comptesDemo(): array
{
    $lignes = bdd()->query(REQUETE_UTILISATEUR . ' ORDER BY u.ordre, u.id')->fetchAll();
    return array_map('compteJson', $lignes);
}

function connexion(array $corps): array
{
    $identifiant = texte($corps, 'identifiant');
    $motDePasse = is_string($corps['motDePasse'] ?? null) ? $corps['motDePasse'] : '';
    // L'application envoie l'id du profil choisi ; un client peut aussi
    // envoyer l'identifiant court (« ines »).
    $q = bdd()->prepare('SELECT id, mot_de_passe_hash FROM utilisateurs WHERE identifiant = ? OR id = ?');
    $q->execute([$identifiant, $identifiant]);
    $ligne = $q->fetch();
    // password_verify sur un hachage factice : même durée si le compte n'existe pas.
    $hash = $ligne['mot_de_passe_hash'] ?? '$2y$10$abcdefghijklmnopqrstuuJ0E8oP0jHgxvqKfF6vC8qQf9I1h3Q2u';
    if (!password_verify($motDePasse, $hash) || !$ligne) {
        throw new ErreurHttp(401, 'Identifiant ou mot de passe incorrect.');
    }
    $jeton = bin2hex(random_bytes(32));
    $jours = (int) config()['duree_session_jours'];
    $maintenant = maintenant();
    bdd()->prepare(
        'INSERT INTO sessions (jeton_hash, utilisateur_id, cree_le, expire_le) VALUES (?, ?, ?, ?)'
    )->execute([
        hash('sha256', $jeton),
        $ligne['id'],
        enSql($maintenant),
        enSql($maintenant->modify("+$jours days")),
    ]);
    return ['jeton' => $jeton, 'compte' => compteJson(utilisateurParId($ligne['id']))];
}

function utilisateurParId(string $id): array
{
    $q = bdd()->prepare(REQUETE_UTILISATEUR . ' WHERE u.id = ?');
    $q->execute([$id]);
    return $q->fetch() ?: throw new ErreurHttp(401, 'Compte inconnu.');
}

function jetonRecu(): ?string
{
    $entete = $_SERVER['HTTP_AUTHORIZATION'] ?? (function_exists('getallheaders')
        ? (array_change_key_case(getallheaders())['authorization'] ?? '')
        : '');
    return preg_match('/^Bearer\s+([0-9a-f]{64})$/i', (string) $entete, $m) ? strtolower($m[1]) : null;
}

/** L'utilisateur de la session ouverte, sinon 401. */
function utilisateurCourant(): array
{
    static $courant = null;
    if ($courant !== null) {
        return $courant;
    }
    $jeton = jetonRecu();
    if ($jeton !== null) {
        $q = bdd()->prepare('SELECT utilisateur_id FROM sessions WHERE jeton_hash = ? AND expire_le > ?');
        $q->execute([hash('sha256', $jeton), enSql(maintenant())]);
        $id = $q->fetchColumn();
        if ($id !== false) {
            return $courant = utilisateurParId($id);
        }
    }
    throw new ErreurHttp(401, 'Session expirée : reconnectez-vous.');
}

/** Refuse la requête si le compte n'a pas l'un de ces rôles. */
function exigerRole(string ...$roles): array
{
    $u = utilisateurCourant();
    if (!in_array($u['role'], $roles, true)) {
        throw new ErreurHttp(403, 'Cette action n’est pas autorisée pour votre compte.');
    }
    return $u;
}

function deconnexion(): void
{
    $jeton = jetonRecu();
    if ($jeton !== null) {
        bdd()->prepare('DELETE FROM sessions WHERE jeton_hash = ?')->execute([hash('sha256', $jeton)]);
    }
}
