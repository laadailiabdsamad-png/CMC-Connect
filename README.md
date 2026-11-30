# CMC Connect

Prototype Flutter pour Android et iOS, préparé pour le concours de la CMC
Casablanca-Settat. Le rapport et les logos fournis sont dans `docs/`.

Quatre espaces :

- **Stagiaire** : accueil avec la prochaine séance, le prochain TP à rendre
  et « Ma demande », planning du groupe, onglet Modules (TP et supports de
  cours, dépôt des rendus), onglet Services (attestation de scolarité),
  apparence (Simple ou Liquid Glass, Clair, Sombre ou Système).
- **Formateur** : planning de la semaine et prochaine séance, fiche d'une
  séance, ajout de supports, création de TP, suivi des rendus.
- **Chef de pôle** : planning de la semaine de chaque groupe du pôle,
  création et modification de séances, brouillon, publication avec contrôle
  des conflits de salle, de formateur et de groupe.
- **Gestionnaire** : demandes de documents, recherche par nom ou groupe,
  filtre par état, passage de « Reçue » à « En traitement » puis à « Prête au
  retrait » avec le lieu de retrait.

## Comptes de démonstration

| Compte | Rôle | Groupe, pôle ou affectations |
| --- | --- | --- |
| Inès | Stagiaire | DEV 201, pôle Digital et Intelligence Artificielle |
| Yassine | Stagiaire | GE 102, pôle Gestion et Commerce |
| M. Amrani | Formateur | Développement mobile pour DEV 201 (et ses autres cours du planning de départ : Programmation Dart pour DEV 201, Développement mobile pour DEV 101) |
| Chef du pôle Digital | Chef de pôle | DEV 201, DEV 101 et ID 102 |
| Gestionnaire · Scolarité | Gestionnaire | Toutes les demandes de documents (dernier compte de la liste, faire défiler) |

Le compte se choisit au lancement. « Profil > Changer de compte » revient au
choix. Salles et formateurs sont partagés entre les pôles. Avec l'API
(voir « Données partagées »), chaque compte se connecte avec le mot de passe
de démonstration `cmc2026`.

## Lancer sur le Samsung S23+

Téléphone branché en USB, débogage USB autorisé. Démonstration sur un seul
téléphone, données enregistrées dessus :

```powershell
cd $env:USERPROFILE\Downloads\CMC_Connect
C:\Users\laada\dev\flutter\bin\flutter.bat run -d R5CW51ZYDLP
```

Pour partager les données entre plusieurs appareils, voir
« Données partagées : API PHP et MySQL » plus bas.

## Préparer la démonstration (mode local)

1. Compte chef, « Profil > Réinitialiser la démonstration » : le planning
   repart du prochain jour de cours ; TP, supports, rendus et demandes de
   documents sont effacés ; les thèmes sont conservés.
2. Mettre sur le téléphone, par exemple dans Téléchargements, un énoncé
   (PDF ou texte) et une réponse d'Inès (une capture d'écran convient).

## Démonstration de l'attestation de scolarité

1. **Inès** : onglet **Services**, « Attestation de scolarité »,
   « Demander ». Nom, filière, année et groupe viennent du compte.
   « Envoyer la demande » : le suivi s'affiche, état « Reçue », avec la date
   de dépôt. Un double appui ne crée qu'une demande ; ensuite, Services
   propose « Voir ma demande ».
2. **Gestionnaire · Scolarité** : la liste « À traiter » s'ouvre. Rechercher
   « DEV 201 », toucher la ligne d'Inès, « Commencer le traitement ».
3. **Inès** : la carte « MA DEMANDE » de l'accueil et l'onglet Services
   affichent « En traitement ». La carte ouvre le même suivi.
4. **Gestionnaire** : rouvrir la demande. Le lieu de retrait est proposé
   (« Bureau de la scolarité », modifiable). « Marquer prête au retrait »,
   puis « Confirmer ».
5. Fermer l'application depuis les applications récentes, la rouvrir.
   **Inès** : « Prête au retrait », « À retirer : Bureau de la scolarité » et
   l'historique daté des trois étapes.
6. **Yassine** : aucune carte « MA DEMANDE », Services propose « Demander ».

Dans cette version, le document est remis en main propre : « Prête au
retrait » est la dernière étape suivie, et la demande reste en cours, donc
une seule attestation par stagiaire tant qu'il n'y a pas d'étape « Retirée ».

## Démonstration chef → formateur → stagiaire

1. **Chef du pôle Digital** : choisir le jour de la séance Développement
   mobile de 10 h de DEV 201, la toucher, salle B08, « Publier ».
2. **M. Amrani** : « Mon planning » montre la prochaine séance en B08 avec
   « Salle modifiée · B12 → B08 ». La toucher : groupe, module, date,
   horaire et salle.
3. « Créer un TP » : groupe et module sont repris de la séance. Saisir un
   titre et une consigne ; l'échéance est proposée une semaine après la
   séance, à 18 h. « Joindre un fichier » (facultatif), puis
   « Publier le TP ».
4. **Inès** : l'accueil affiche « TP À RENDRE ». Onglet **Modules**, toucher
   le TP : consigne et énoncé joint. « Déposer mon fichier ».
5. **Yassine** : onglet Modules, « Aucun TP pour votre groupe. »
6. Fermer l'application depuis les applications récentes, la rouvrir.
   **M. Amrani**, onglet **TP** : « 1 rendu ». Toucher le TP, puis
   « Inès » (avec la date de dépôt) : le fichier s'ouvre avec l'application
   choisie par Android.

Depuis la fiche d'une séance, « Ajouter un support » publie un document de
cours que le groupe retrouve dans Modules.

## Démonstration du chef de pôle

1. **Inès** : l'accueil affiche Développement mobile, 10 h 00, salle B12.
2. **Chef** : toucher la séance, salle B08, « Enregistrer le brouillon ». La
   carte affiche « B12 → B08 · Modification en attente ». Inès voit encore
   B12.
3. **Chef** : rouvrir la séance, « Publier ». Inès voit B08 dans Accueil et
   Planning, avec « Salle modifiée · B12 → B08 ».
4. **Yassine** : son planning n'a pas changé.
5. **Chef**, jour de cours qui suit (DEV 201 y a Programmation Dart à
   8 h 30, parfois la semaine suivante) : « Ajouter une séance »,
   Développement mobile, Mme Tazi, salle B08, de 10 h 30 à 12 h 30,
   « Publier ». Refus : « Salle B08 déjà réservée de 11 h à 13 h
   (groupe GE 102). » Passer la salle à B05 et publier de nouveau.

## Tests

Tests de l'API PHP, sur la base `cmc_connect_test` (jamais la base de
démonstration), avec l'API de test démarrée à côté :

```powershell
powershell -ExecutionPolicy Bypass -File backend\windows\demarrer-api.ps1 -Port 8001 -Hote 127.0.0.1 -Base cmc_connect_test
```

```powershell
powershell -ExecutionPolicy Bypass -File backend\windows\tester-api.ps1
```

Ils rejouent B12 → B08, les conflits, deux publications simultanées par
deux processus PHP, les droits, les TP et fichiers, les attestations et la
relance de l'initialisation.

Tests Flutter : `flutter test` tourne désormais sur ce PC, mais les tests
« petit écran » des espaces existants y échouent (17 tests, déjà avant
l'API) : ils sont calibrés pour le téléphone, dont le rendu du texte
diffère. La référence reste la série complète sur le téléphone :

```powershell
C:\Users\laada\dev\flutter\bin\flutter.bat test integration_test/appareil_test.dart -d R5CW51ZYDLP
```

Laisser le téléphone déverrouillé, sans ouvrir d'autre application, pendant
environ quatre minutes : une application passée au premier plan interrompt la
série. À la fin, `flutter test` désinstalle l'application ; relancer
`flutter run` pour la retrouver. Dans les tests, le choix et l'ouverture des
fichiers sont simulés ; le parcours réel avec le sélecteur d'Android se
vérifie à la main (étapes ci-dessus).

| Fichier | Contenu |
| --- | --- |
| `backend/tests/tests_api.php` | API PHP : 47 vérifications (planning, conflits, concurrence, droits, fichiers, demandes, sessions) |
| `test/api_test.dart` | Branchement réseau avec un faux serveur : jeton, refus et champs, coupure, session expirée, multipart, connexion, actualisation qui échoue |
| `test/demandes_test.dart` | Demandes : contenu, double envoi, isolation, étapes datées, lieu de retrait, échec d'enregistrement, redémarrage |
| `test/parcours_gestionnaire_test.dart` | Scénario Inès → gestionnaire → Yassine dans l'interface, échecs et réessai, recherche et filtres, petits écrans |
| `test/travaux_test.dart` | Séances du formateur, TP, supports, rendus, droits d'affectation, isolation des groupes, échecs d'écriture, fichiers réels sur le téléphone |
| `test/parcours_formateur_test.dart` | Chef → formateur → Inès → formateur dans l'interface, Yassine, petit écran et texte agrandi |
| `test/planification_test.dart` | Brouillon, publication, conflits, chevauchements, droits, publications simultanées |
| `test/parcours_chef_test.dart` | Critères d'acceptation de l'espace chef dans l'interface |
| `test/parcours_test.dart` | Parcours stagiaire et apparence |
| `test/donnees_test.dart`, `test/theme_test.dart` | Données de départ, réglages par compte, contrastes |

## Organisation

| Dossier | Rôle |
| --- | --- |
| `lib/modeles/` | Comptes (stagiaire, formateur et affectations, chef, gestionnaire), groupes, séances, planification, TP, supports, rendus, demandes |
| `lib/donnees/` | `PlanningRepository`, `TravauxRepository` et `DemandesRepository` (contrats), `PlanningFictif`, `TravauxLocaux` et `DemandesLocales` (données enregistrées sur le téléphone), fichiers, conflits, données de démonstration, `Authentification` |
| `lib/donnees/api/` | `ClientApi` (jeton de session, délais, erreurs réseau), `PlanningApi`, `TravauxApi`, `DemandesApi`, `AuthentificationApi`, `FichiersServeur` : les mêmes contrats, servis par l'API |
| `lib/etat/` | `Session` (compte actif, séances, travaux, connexion), `EspaceChef` (groupe, semaine et jour choisis) |
| `backend/` | API PHP (`public/index.php`, `src/`), migrations MySQL, script d'initialisation, tests de l'API, scripts Windows (`windows/`) |
| `lib/ecrans/` | Un dossier par espace : `stagiaire/` (accueil, planning, modules, services), `formateur/`, `chef/`, `gestionnaire/` ; écrans communs à la racine (choix du profil, profil, apparence) |
| `lib/theme/`, `lib/widgets/` | Thèmes Simple et Liquid Glass, composants |

## Données partagées : API PHP et MySQL

Sans option, l'application garde ses données sur le téléphone (une seule
démonstration, en changeant de compte). Avec `CMC_API_URL`, elle utilise
l'API PHP du dossier `backend/` et la base MySQL `cmc_connect_demo` : chaque
appareil se connecte à son compte, et tous voient les mêmes séances, TP,
fichiers et demandes. Le code Dart ne change pas : l'adresse est donnée au
lancement.

### Préparer le PC (une seule fois)

PHP 8.4 et MySQL 8.4, en versions portables (sans installateur), dans
`C:\Users\laada\dev\php` et `C:\Users\laada\dev\mysql`. Ailleurs, passer
`-Php <chemin de php.exe>` et `-MysqlDir <dossier>` aux scripts.

```powershell
cd $env:USERPROFILE\Downloads\CMC_Connect
```

```powershell
powershell -ExecutionPolicy Bypass -File backend\windows\preparer-mysql.ps1
```

Ce script initialise MySQL dans `C:\Users\laada\dev\mysql-data`, le démarre
sur `127.0.0.1:3306` uniquement, crée les bases `cmc_connect_demo` et
`cmc_connect_test` et le compte `cmc_api`, puis écrit
`backend\config.local.php`. Ce fichier contient le mot de passe MySQL et
n'est pas suivi par Git ; le mot de passe root reste dans
`C:\Users\laada\dev\mysql-root.txt`. Après un redémarrage du PC, relancer
le même script : il redémarre MySQL sans rien effacer.

```powershell
powershell -ExecutionPolicy Bypass -File backend\windows\initialiser-base.ps1
```

Applique les migrations (`backend/migrations`) et crée les comptes, groupes,
salles et le planning de démonstration (Inès en B12 à 10 h, prochain jour de
cours). Relançable : aucun compte dupliqué, et les TP, supports, rendus et
demandes ne sont jamais effacés. Pour rejouer le scénario B12 → B08, ajouter
`-Replanifier` : les douze séances de démonstration reviennent à leur état
de départ, à partir d'aujourd'hui.

### Démarrer l'API

```powershell
powershell -ExecutionPolicy Bypass -File backend\windows\demarrer-api.ps1
```

L'API écoute sur le port 8000 et affiche les adresses à utiliser. Laisser
la fenêtre ouverte : elle journalise chaque requête. La première fois,
Windows peut demander d'autoriser `php` dans le pare-feu : cocher
**Réseaux privés** seulement.

### Lancer Flutter avec la bonne adresse

Mot de passe des comptes de démonstration : `cmc2026` (modifiable dans
`backend\config.local.php`, puis relancer `initialiser-base.ps1`).

Émulateur Android (`10.0.2.2` désigne le PC depuis l'émulateur) :

```powershell
C:\Users\laada\dev\flutter\bin\flutter.bat run -d emulator-5554 --dart-define=CMC_API_URL=http://10.0.2.2:8000
```

S23+ sur le même Wi-Fi que le PC (remplacer l'adresse par celle qu'affiche
`demarrer-api.ps1`) :

```powershell
C:\Users\laada\dev\flutter\bin\flutter.bat run -d R5CW51ZYDLP --dart-define=CMC_API_URL=http://192.168.1.2:8000
```

S23+ branché en USB, sans Wi-Fi commun : le câble transporte le port 8000.

```powershell
& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe" -s R5CW51ZYDLP reverse tcp:8000 tcp:8000
```

```powershell
C:\Users\laada\dev\flutter\bin\flutter.bat run -d R5CW51ZYDLP --dart-define=CMC_API_URL=http://127.0.0.1:8000
```

Sans `--dart-define`, l'application reste en mode local, comme avant.

### Deux clients sur un seul téléphone

Faute de second appareil, une seconde installation tourne à côté de la
première (« CMC Connect 2 », identifiant `ma.concours.cmc_connect.client2`,
données et session séparées). Les deux s'affichent en écran partagé :

```powershell
C:\Users\laada\dev\flutter\bin\flutter.bat run -d R5CW51ZYDLP --dart-define=CMC_API_URL=http://127.0.0.1:8000 --dart-define=CMC_SECOND_CLIENT=true
```

### Démonstration B12 → B08 sur deux clients

Préparer : `initialiser-base.ps1 -Replanifier`, puis démarrer l'API.

1. Client 1 : **Inès**. L'accueil montre la prochaine séance, salle B12.
2. Client 2 : **Chef du pôle Digital**, groupe DEV 201, jour de la séance,
   séance de 10 h, salle **B08**, « Enregistrer le brouillon » : la carte
   indique « B12 → B08 · Modification en attente ».
3. Client 1 : tirer l'accueil vers le bas. Inès voit toujours **B12**.
4. Client 2 : rouvrir la séance, « Publier ».
5. Client 1 : tirer vers le bas. Inès voit **B08** et « Salle modifiée : B08
   remplace B12 ». Sur un client, « Profil > Changer de compte » puis
   **M. Amrani** : il voit aussi B08.

TP : M. Amrani ouvre la séance, « Ajouter un support » puis « Créer un TP ».
Sur l'autre client, Inès tire Modules vers le bas, ouvre le support (il est
téléchargé depuis le serveur), ouvre le TP et dépose sa réponse. M. Amrani
voit le rendu dans l'onglet TP et l'ouvre.

Attestation : Inès, Services, « Envoyer la demande ». Sur l'autre client,
**Gestionnaire · Scolarité** : « Commencer le traitement », puis « Marquer
prête au retrait » (Bureau de la scolarité). Inès tire l'accueil vers le
bas : la carte « MA DEMANDE » donne le lieu, le suivi montre les trois
étapes. Yassine ne voit aucune demande d'Inès.

### Ce que fait le serveur

- **Session** : `POST /api/connexion` vérifie le mot de passe et renvoie un
  jeton (seule son empreinte SHA-256 est en base). Chaque requête l'envoie ;
  le serveur en déduit le compte, son rôle, son groupe ou son pôle.
  L'application n'envoie jamais son rôle.
- **Planning** : brouillon et version publiée sont séparés ; le stagiaire et
  le formateur ne lisent que la version publiée. La publication vérifie les
  horaires et les conflits de salle, de formateur et de groupe dans une
  transaction qui verrouille la ligne `verrous.planning` : si deux chefs
  publient en même temps, le second voit la réservation du premier et reçoit
  le refus « Salle … déjà réservée de … à … ».
- **Fichiers** : rangés dans `backend/stockage/` (hors Git, hors dossier
  public), 20 Mo au plus. `GET /api/fichiers/{id}` n'est servi qu'au groupe
  destinataire et au formateur auteur (supports, énoncés), ou à l'auteur du
  rendu et au formateur du TP (rendus).
- **Demandes** : une contrainte d'unicité (stagiaire, document) empêche les
  doubles envois, même simultanés ; seul un gestionnaire change l'état, dans
  l'ordre, avec la date de chaque étape.
- **Échecs** : « Publié », « Envoyé » ou « Déposé » ne s'affichent qu'après la
  réponse du serveur. En cas de coupure, l'écran garde la saisie, dit quelle
  opération a échoué (enregistrement du brouillon, publication, envoi de la
  demande, dépôt du rendu…) et propose de réessayer. Une actualisation qui
  échoue laisse les dernières données affichées et le signale.
- Sur le serveur, « Réinitialiser la démonstration » n'apparaît plus dans le
  profil du chef : les données sont communes à tous les appareils, on les
  remet à zéro depuis le PC (`initialiser-base.ps1 -Replanifier`).

## Ce qui reste à faire

- **HTTPS** : en production, l'API sera servie en HTTPS (Apache ou Nginx
  avec PHP-FPM) et l'autorisation HTTP de
  `android/app/src/main/res/xml/network_security_config.xml` sera retirée.
- **Serveur intégré de PHP** : sous Windows, il traite une requête à la fois.
  Cela suffit pour la démonstration ; les publications simultanées sont tout
  de même protégées par le verrou MySQL, vérifié dans les tests avec deux
  processus PHP.
- **Notifications** : après une publication, le groupe et le formateur
  voient le changement en tirant l'écran vers le bas, ou en revenant dans
  l'application. Il n'y a pas encore de notification push.
- **Comptes** : les comptes de démonstration partagent un mot de passe. De
  vrais comptes demanderont une création par l'administration et un
  changement de mot de passe.

Les personnes, groupes et horaires sont fictifs.
