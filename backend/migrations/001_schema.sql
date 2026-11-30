-- Schéma de CMC Connect. Les heures sont en heure locale (Africa/Casablanca),
-- comme dans l'application.

CREATE TABLE poles (
  id VARCHAR(40) PRIMARY KEY,
  nom VARCHAR(120) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE groupes (
  id VARCHAR(40) PRIMARY KEY,
  code VARCHAR(20) NOT NULL,
  filiere VARCHAR(160) NOT NULL,
  annee VARCHAR(20) NOT NULL,
  pole_id VARCHAR(40) NOT NULL,
  CONSTRAINT fk_groupe_pole FOREIGN KEY (pole_id) REFERENCES poles (id)
) ENGINE=InnoDB;

CREATE TABLE modules (
  pole_id VARCHAR(40) NOT NULL,
  nom VARCHAR(120) NOT NULL,
  PRIMARY KEY (pole_id, nom),
  CONSTRAINT fk_module_pole FOREIGN KEY (pole_id) REFERENCES poles (id)
) ENGINE=InnoDB;

-- Tous les formateurs ne se connectent pas : seul M. Amrani a un compte.
CREATE TABLE formateurs (
  nom VARCHAR(80) PRIMARY KEY
) ENGINE=InnoDB;

CREATE TABLE salles (
  nom VARCHAR(20) PRIMARY KEY
) ENGINE=InnoDB;

CREATE TABLE utilisateurs (
  id VARCHAR(40) PRIMARY KEY,
  identifiant VARCHAR(40) NOT NULL UNIQUE,
  mot_de_passe_hash VARCHAR(255) NOT NULL,
  role ENUM('stagiaire', 'formateur', 'chef', 'gestionnaire') NOT NULL,
  nom VARCHAR(80) NOT NULL,
  ordre INT NOT NULL DEFAULT 0,
  groupe_id VARCHAR(40) NULL,
  pole_id VARCHAR(40) NULL,
  CONSTRAINT fk_utilisateur_groupe FOREIGN KEY (groupe_id) REFERENCES groupes (id),
  CONSTRAINT fk_utilisateur_pole FOREIGN KEY (pole_id) REFERENCES poles (id)
) ENGINE=InnoDB;

-- Le jeton n'est conservé que sous forme d'empreinte SHA-256.
CREATE TABLE sessions (
  jeton_hash CHAR(64) PRIMARY KEY,
  utilisateur_id VARCHAR(40) NOT NULL,
  cree_le DATETIME NOT NULL,
  expire_le DATETIME NOT NULL,
  CONSTRAINT fk_session_utilisateur FOREIGN KEY (utilisateur_id) REFERENCES utilisateurs (id) ON DELETE CASCADE
) ENGINE=InnoDB;

-- Un formateur enseigne un module à un groupe.
CREATE TABLE affectations (
  utilisateur_id VARCHAR(40) NOT NULL,
  groupe_id VARCHAR(40) NOT NULL,
  module VARCHAR(120) NOT NULL,
  PRIMARY KEY (utilisateur_id, groupe_id, module),
  CONSTRAINT fk_affectation_utilisateur FOREIGN KEY (utilisateur_id) REFERENCES utilisateurs (id),
  CONSTRAINT fk_affectation_groupe FOREIGN KEY (groupe_id) REFERENCES groupes (id)
) ENGINE=InnoDB;

-- Une séance : sa version publiée (pub_*) et, éventuellement, un brouillon
-- (br_*). Le groupe et le formateur ne voient que la version publiée.
CREATE TABLE seances (
  id VARCHAR(64) PRIMARY KEY,
  pub_groupe_id VARCHAR(40) NULL,
  pub_module VARCHAR(120) NULL,
  pub_formateur VARCHAR(80) NULL,
  pub_salle VARCHAR(20) NULL,
  pub_debut DATETIME NULL,
  pub_fin DATETIME NULL,
  br_groupe_id VARCHAR(40) NULL,
  br_module VARCHAR(120) NULL,
  br_formateur VARCHAR(80) NULL,
  br_salle VARCHAR(20) NULL,
  br_debut DATETIME NULL,
  br_fin DATETIME NULL,
  salle_precedente VARCHAR(20) NULL,
  modifiee_le DATETIME NOT NULL,
  modifiee_par VARCHAR(40) NULL,
  KEY idx_pub_creneau (pub_debut, pub_fin),
  KEY idx_pub_groupe (pub_groupe_id, pub_debut),
  KEY idx_br_groupe (br_groupe_id, br_debut)
) ENGINE=InnoDB;

-- Ligne verrouillée pendant chaque publication : deux chefs qui publient en
-- même temps passent l'un après l'autre et voient le résultat du premier.
CREATE TABLE verrous (
  nom VARCHAR(40) PRIMARY KEY
) ENGINE=InnoDB;
INSERT INTO verrous (nom) VALUES ('planning');

CREATE TABLE fichiers (
  id VARCHAR(64) PRIMARY KEY,
  nom VARCHAR(255) NOT NULL,
  taille INT NOT NULL,
  type_mime VARCHAR(120) NOT NULL,
  depose_par VARCHAR(40) NOT NULL,
  depose_le DATETIME NOT NULL,
  CONSTRAINT fk_fichier_utilisateur FOREIGN KEY (depose_par) REFERENCES utilisateurs (id)
) ENGINE=InnoDB;

CREATE TABLE supports (
  id VARCHAR(64) PRIMARY KEY,
  groupe_id VARCHAR(40) NOT NULL,
  module VARCHAR(120) NOT NULL,
  seance_id VARCHAR(64) NOT NULL,
  formateur_id VARCHAR(40) NOT NULL,
  formateur_nom VARCHAR(80) NOT NULL,
  titre VARCHAR(120) NOT NULL,
  fichier_id VARCHAR(64) NOT NULL,
  publie_le DATETIME NOT NULL,
  KEY idx_support_groupe (groupe_id),
  CONSTRAINT fk_support_formateur FOREIGN KEY (formateur_id) REFERENCES utilisateurs (id),
  CONSTRAINT fk_support_fichier FOREIGN KEY (fichier_id) REFERENCES fichiers (id)
) ENGINE=InnoDB;

CREATE TABLE tps (
  id VARCHAR(64) PRIMARY KEY,
  groupe_id VARCHAR(40) NOT NULL,
  module VARCHAR(120) NOT NULL,
  seance_id VARCHAR(64) NOT NULL,
  formateur_id VARCHAR(40) NOT NULL,
  formateur_nom VARCHAR(80) NOT NULL,
  titre VARCHAR(120) NOT NULL,
  consigne TEXT NOT NULL,
  echeance DATETIME NOT NULL,
  publie_le DATETIME NOT NULL,
  fichier_id VARCHAR(64) NULL,
  KEY idx_tp_groupe (groupe_id),
  CONSTRAINT fk_tp_formateur FOREIGN KEY (formateur_id) REFERENCES utilisateurs (id),
  CONSTRAINT fk_tp_fichier FOREIGN KEY (fichier_id) REFERENCES fichiers (id)
) ENGINE=InnoDB;

-- Un rendu par TP et par stagiaire : un nouveau dépôt remplace l'ancien.
CREATE TABLE rendus (
  id VARCHAR(64) PRIMARY KEY,
  tp_id VARCHAR(64) NOT NULL,
  stagiaire_id VARCHAR(40) NOT NULL,
  stagiaire_nom VARCHAR(80) NOT NULL,
  fichier_id VARCHAR(64) NOT NULL,
  depose_le DATETIME NOT NULL,
  UNIQUE KEY uq_rendu (tp_id, stagiaire_id),
  CONSTRAINT fk_rendu_tp FOREIGN KEY (tp_id) REFERENCES tps (id),
  CONSTRAINT fk_rendu_stagiaire FOREIGN KEY (stagiaire_id) REFERENCES utilisateurs (id),
  CONSTRAINT fk_rendu_fichier FOREIGN KEY (fichier_id) REFERENCES fichiers (id)
) ENGINE=InnoDB;

-- Une demande par stagiaire et par document : la contrainte d'unicité
-- empêche les doubles envois, même simultanés.
CREATE TABLE demandes (
  id VARCHAR(64) PRIMARY KEY,
  type VARCHAR(40) NOT NULL,
  stagiaire_id VARCHAR(40) NOT NULL,
  stagiaire_nom VARCHAR(80) NOT NULL,
  groupe_id VARCHAR(40) NOT NULL,
  groupe VARCHAR(20) NOT NULL,
  filiere VARCHAR(160) NOT NULL,
  annee VARCHAR(20) NOT NULL,
  UNIQUE KEY uq_demande (stagiaire_id, type),
  CONSTRAINT fk_demande_stagiaire FOREIGN KEY (stagiaire_id) REFERENCES utilisateurs (id)
) ENGINE=InnoDB;

CREATE TABLE etapes_demande (
  demande_id VARCHAR(64) NOT NULL,
  rang INT NOT NULL,
  etat ENUM('recue', 'enTraitement', 'prete') NOT NULL,
  le DATETIME NOT NULL,
  lieu VARCHAR(160) NULL,
  par VARCHAR(40) NULL,
  PRIMARY KEY (demande_id, rang),
  CONSTRAINT fk_etape_demande FOREIGN KEY (demande_id) REFERENCES demandes (id) ON DELETE CASCADE
) ENGINE=InnoDB;
