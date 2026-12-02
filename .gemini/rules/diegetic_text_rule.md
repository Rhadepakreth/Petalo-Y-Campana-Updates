---
description: Consigne absolue de direction artistique diégétique concernant tout texte 3D dans Pétalo y Campana
---

# CONSIGNE ABSOLUE — ZÉRO TEXTE 3D NON JUSTIFIÉ PHYSIQUEMENT

Dans l'ensemble du projet **Pétalo y Campana** (scènes `.tscn`, scripts `.gd`, génération procédurale et pipeline artistique), cette règle est **non négociable et sans aucune exception autre que celle mentionnée ci-dessous** :

1. **Interdiction formelle des textes 3D flottants (`Label3D` en l'air ou en mode `billboard`)** :
   - Il est strictement interdit d'afficher dans l'espace 3D le nom d'un lieu (*« Autel de la Veillée »*, *« Maison Ouverte »*, *« Judas [E] »*, *« Quartier... »*), le nom d'un objet/item au sol, un indicateur d'état (*« [Parle] »*, *« [Murmure...] »*, *« [Mictlán] »*) ou une aide d'interaction en 3D.
2. **Seule et unique exception autorisée en flottant** :
   - **Le nom du joueur au-dessus de son personnage** (`_name_label` sur `PlayerController`, contenant exclusivement le nom du joueur, sans suffixe technique ni numéro de maison).
3. **Exigence de support physique diégétique pour tout autre nom** :
   - Tout nom affiché dans le monde 3D doit être **gravé ou peint à plat (`BILLBOARD_DISABLED`) sur un véritable objet 3D physique justifié dans l'univers mexicain** :
     - **Plaque nominative de maison** : plaque en céramique Talavera et fer forgé fixée sur la façade d'une maison habitée, portant uniquement le nom de son propriétaire.
     - **Plaque nominative de cierge sur *La Ofrenda*** : chevalet / plaque ex-voto physique en laiton et céramique posé au pied de chaque cierge individuel sur l'autel central pour le vote.
