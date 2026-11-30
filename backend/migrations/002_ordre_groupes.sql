-- Ordre d'affichage des groupes : le chef arrive sur le premier groupe de
-- son pôle (DEV 201 pour la démonstration), comme dans l'application locale.
ALTER TABLE groupes ADD COLUMN ordre INT NOT NULL DEFAULT 0;
