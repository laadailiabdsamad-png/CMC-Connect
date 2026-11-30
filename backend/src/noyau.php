<?php

declare(strict_types=1);

/**
 * Refus motivé, renvoyé tel quel à l'application : chaque problème a un
 * message en français et, si possible, le champ du formulaire concerné.
 */
final class Refus extends RuntimeException
{
    /** @param list<array{message: string, champ: ?string}> $problemes */
    public function __construct(public readonly array $problemes, public readonly int $statut = 422)
    {
        parent::__construct(implode(' ', array_column($problemes, 'message')));
    }

    public static function un(string $message, ?string $champ = null, int $statut = 422): self
    {
        return new self([['message' => $message, 'champ' => $champ]], $statut);
    }
}

/** Erreur HTTP simple : session absente (401), droit (403), adresse (404). */
final class ErreurHttp extends RuntimeException
{
    public function __construct(public readonly int $statut, string $message)
    {
        parent::__construct($message);
    }
}

const NBSP = "\u{00A0}";

function config(): array
{
    static $config = null;
    if ($config === null) {
        $fichier = __DIR__ . '/../config.local.php';
        if (!is_file($fichier)) {
            throw new RuntimeException(
                'backend/config.local.php manquant : lancez backend\\windows\\preparer-mysql.ps1.'
            );
        }
        $config = require $fichier;
        date_default_timezone_set($config['fuseau']);
    }
    return $config;
}

function bdd(): PDO
{
    static $pdo = null;
    if ($pdo === null) {
        $c = config()['bdd'];
        $pdo = new PDO(
            "mysql:host={$c['hote']};port={$c['port']};dbname={$c['base']};charset=utf8mb4",
            $c['utilisateur'],
            $c['mot_de_passe'],
            [
                PDO::ATTR_ERRMODE => PDO::ERRMODE_EXCEPTION,
                PDO::ATTR_DEFAULT_FETCH_MODE => PDO::FETCH_ASSOC,
                PDO::ATTR_EMULATE_PREPARES => false,
                PDO::ATTR_STRINGIFY_FETCHES => false,
            ],
        );
    }
    return $pdo;
}

/**
 * Exécute [$action] dans une transaction : tout est enregistré, ou rien.
 *
 * @template T
 * @param callable(PDO): T $action
 * @return T
 */
function transaction(callable $action): mixed
{
    $pdo = bdd();
    $pdo->beginTransaction();
    try {
        $resultat = $action($pdo);
        $pdo->commit();
        return $resultat;
    } catch (Throwable $e) {
        if ($pdo->inTransaction()) {
            $pdo->rollBack();
        }
        throw $e;
    }
}

function maintenant(): DateTimeImmutable
{
    config();
    $d = new DateTimeImmutable('now');
    return $d->setTime((int) $d->format('G'), (int) $d->format('i'), (int) $d->format('s'));
}

function enSql(DateTimeImmutable $d): string
{
    return $d->format('Y-m-d H:i:s');
}

/** « 2026-11-30 10:00:00 » → « 2026-11-30T10:00:00 », heure locale. */
function enIso(?string $sql): ?string
{
    return $sql === null ? null : str_replace(' ', 'T', substr($sql, 0, 19));
}

function depuisSql(string $sql): DateTimeImmutable
{
    return new DateTimeImmutable($sql);
}

/** Lit une date envoyée par l'application (heure locale, sans fuseau). */
function lireDate(mixed $valeur): ?DateTimeImmutable
{
    if (!is_string($valeur) || $valeur === '') {
        return null;
    }
    try {
        $d = new DateTimeImmutable($valeur);
    } catch (Exception) {
        return null;
    }
    $d = $d->setTimezone(new DateTimeZone(date_default_timezone_get()));
    return $d->setTime((int) $d->format('G'), (int) $d->format('i'), (int) $d->format('s'));
}

/** « 11 h » ou « 8 h 30 », comme dans l'application. */
function heureCourte(DateTimeImmutable $d): string
{
    $h = $d->format('G');
    $m = $d->format('i');
    return $m === '00' ? $h . NBSP . 'h' : $h . NBSP . 'h' . NBSP . $m;
}

function nouvelId(string $prefixe): string
{
    return $prefixe . '-' . bin2hex(random_bytes(8));
}

function texte(array $corps, string $cle): string
{
    $v = $corps[$cle] ?? '';
    return is_string($v) ? trim($v) : '';
}

/** Corps JSON de la requête. */
function corpsJson(): array
{
    $brut = file_get_contents('php://input');
    if ($brut === '' || $brut === false) {
        return [];
    }
    $json = json_decode($brut, true);
    if (!is_array($json)) {
        throw new ErreurHttp(400, 'Requête illisible.');
    }
    return $json;
}

function repondre(int $statut, mixed $donnees): void
{
    http_response_code($statut);
    header('Content-Type: application/json; charset=utf-8');
    header('Cache-Control: no-store');
    echo json_encode($donnees, JSON_UNESCAPED_UNICODE | JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR);
}
