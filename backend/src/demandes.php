<?php

declare(strict_types=1);

/**
 * Demandes de documents. Un stagiaire ne lit que ses demandes ; seul un
 * gestionnaire change leur état, dans l'ordre Reçue → En traitement →
 * Prête au retrait.
 */

const TYPES_DOCUMENT = ['attestationScolarite'];
const LIBELLES_ETAT = ['recue' => 'Reçue', 'enTraitement' => 'En traitement', 'prete' => 'Prête au retrait'];

/** @param list<array> $demandes */
function demandesJson(array $demandes): array
{
    if (!$demandes) {
        return [];
    }
    $ids = array_column($demandes, 'id');
    $q = bdd()->prepare(
        'SELECT * FROM etapes_demande WHERE demande_id IN (' . implode(',', array_fill(0, count($ids), '?')) . ')
         ORDER BY demande_id, rang'
    );
    $q->execute($ids);
    $etapes = [];
    foreach ($q->fetchAll() as $e) {
        $etapes[$e['demande_id']][] = ['etat' => $e['etat'], 'le' => enIso($e['le']), 'lieu' => $e['lieu']];
    }
    $json = array_map(fn (array $d) => [
        'id' => $d['id'],
        'type' => $d['type'],
        'stagiaire' => $d['stagiaire_id'],
        'stagiaireNom' => $d['stagiaire_nom'],
        'groupeId' => $d['groupe_id'],
        'groupe' => $d['groupe'],
        'filiere' => $d['filiere'],
        'annee' => $d['annee'],
        'historique' => $etapes[$d['id']] ?? [],
    ], $demandes);
    // Les plus récentes d'abord.
    usort($json, fn (array $a, array $b) => strcmp($b['historique'][0]['le'] ?? '', $a['historique'][0]['le'] ?? ''));
    return $json;
}

function listeDemandes(): array
{
    $u = exigerRole('stagiaire', 'gestionnaire');
    $demandes = $u['role'] === 'stagiaire'
        ? requete('SELECT * FROM demandes WHERE stagiaire_id = ?', [$u['id']])
        : requete('SELECT * FROM demandes');
    return demandesJson($demandes);
}

function lireDemande(string $id): array
{
    return demandesJson(requete('SELECT * FROM demandes WHERE id = ?', [$id]))[0];
}

/**
 * Crée la demande « Reçue », ou renvoie celle déjà en cours. La contrainte
 * d'unicité (stagiaire, document) garantit une seule demande, même si deux
 * envois arrivent en même temps.
 */
function demander(array $corps): array
{
    $u = exigerRole('stagiaire');
    $type = texte($corps, 'type');
    if (!in_array($type, TYPES_DOCUMENT, true)) {
        throw Refus::un('Ce document ne peut pas être demandé.');
    }
    $id = transaction(function (PDO $pdo) use ($u, $type) {
        $nouvel = nouvelId('demande');
        $insertion = $pdo->prepare(
            'INSERT IGNORE INTO demandes (id, type, stagiaire_id, stagiaire_nom, groupe_id, groupe, filiere, annee)
             VALUES (?, ?, ?, ?, ?, ?, ?, ?)'
        );
        $insertion->execute([
            $nouvel, $type, $u['id'], $u['nom'], $u['groupe_id'], $u['groupe_code'], $u['filiere'], $u['annee'],
        ]);
        if ($insertion->rowCount() === 1) {
            $pdo->prepare("INSERT INTO etapes_demande (demande_id, rang, etat, le, par) VALUES (?, 1, 'recue', ?, ?)")
                ->execute([$nouvel, enSql(maintenant()), $u['id']]);
            return $nouvel;
        }
        $q = $pdo->prepare('SELECT id FROM demandes WHERE stagiaire_id = ? AND type = ?');
        $q->execute([$u['id'], $type]);
        return $q->fetchColumn();
    });
    return lireDemande($id);
}

function avancerDemande(string $id, string $attendu, string $nouvel, ?string $lieu = null): array
{
    $u = exigerRole('gestionnaire');
    transaction(function (PDO $pdo) use ($u, $id, $attendu, $nouvel, $lieu) {
        $q = $pdo->prepare('SELECT id FROM demandes WHERE id = ? FOR UPDATE');
        $q->execute([$id]);
        if ($q->fetchColumn() === false) {
            throw Refus::un('Cette demande n’existe plus.', null, 404);
        }
        $q = $pdo->prepare('SELECT rang, etat FROM etapes_demande WHERE demande_id = ? ORDER BY rang DESC LIMIT 1');
        $q->execute([$id]);
        $derniere = $q->fetch();
        if ($derniere['etat'] !== $attendu) {
            throw Refus::un(
                'Cette demande est déjà « ' . LIBELLES_ETAT[$derniere['etat']] . ' ». Actualisez la liste.',
                null,
                409,
            );
        }
        $pdo->prepare('INSERT INTO etapes_demande (demande_id, rang, etat, le, lieu, par) VALUES (?, ?, ?, ?, ?, ?)')
            ->execute([$id, $derniere['rang'] + 1, $nouvel, enSql(maintenant()), $lieu, $u['id']]);
    });
    return lireDemande($id);
}

function commencerTraitement(string $id): array
{
    return avancerDemande($id, 'recue', 'enTraitement');
}

function marquerPrete(string $id, array $corps): array
{
    exigerRole('gestionnaire');
    $lieu = texte($corps, 'lieu');
    if ($lieu === '') {
        throw Refus::un('Indiquez le lieu de retrait.', 'lieu');
    }
    return avancerDemande($id, 'enTraitement', 'prete', mb_substr($lieu, 0, 160));
}
