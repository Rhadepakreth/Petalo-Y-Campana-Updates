# Pétalo y Campana — La Veillée de San Luto

Adaptation en jeu vidéo 3D (Godot 4.7) librement inspirée de *Blood on the Clocktower*, transposée dans le folklore mexicain lors de la semaine préparatoire du **Día de los Muertos** au village isolé de **San Luto**.

> **Règle Absolue du Cahier des Charges (Diégèse 3D) :** Aucun texte 3D non justifié physiquement ne doit exister dans le monde du jeu (ni nom de lieu, ni nom d'item, ni texte flottant), **à la seule exception du nom du joueur au-dessus de son personnage**. Tout autre nom dans le décor doit être inscrit sur un vrai support physique justifié : **plaque nominative de façade** sur la maison de chaque joueur et **plaque nominative physique devant chaque cierge** sur *La Gran Ofrenda*.

---

## Points Clés de la Production

- **Jouable intégralement en Solo (6 Bots IA humains) ou en LAN** :
  - Chaque habitant possède une identité mexicaine (*Don Mateo*, *Doña Remedios*, *Jacinto*, *Valentina*, *Aurelio*, *Lupita*, *Don Prudencio*...), une maison attitrée, un avatar 3D animé (`Idle` / `Walk` / `Run`) issu du kit *Día de Muertos* et une personnalité sociale propre.
  - Les bots enquêtent physiquement (traces de boue/pétales, carnets au sol, œilleton nocturne), préparent la fête sur la Plaza Mayor, partagent leurs indices à voix haute ou en **murmure confidentiel**, détectent les doubles déclarations de rôles (*double-claims*), rédigent leur carnet personnel, tandis que le camp d'*El Nahual* choisit des rôles de bluff cohérents, complote en secret et sabote les preuves.
- **Chat Vocal Spatialisé par Notifications HUD & Occlusion Physique** (`VoiceChatSystem`) :
  - **Parole normale (`≤ 12,5 m`, `24 m` au Procès)** : affichée avec le nom coloré de l'interlocuteur, sa distance et sa réplique.
  - **Murmure confidentiel (`≤ 3,0 m`)** : affiché sous forme de notification secrète `[MURMURE]` uniquement à très courte portée ; entre `3 m` et `6 m` en vue directe, seul un indice visuel discret signale que deux habitants chuchotent.
  - **Occlusion des murs & Écoute aux portes (`Clic Droit`)** : derrière un mur ou une porte fermée (`Layer 1`), les voix sont étouffées et fragmentées, sauf si le joueur colle son oreille à la paroi (`Clic Droit`).
  - **Dialogue actif du joueur (`[C]`)** : permet d'interroger les habitants, de déclarer son rôle (vérité ou bluff !) ou d'exprimer un soupçon, en voix publique ou en murmure.
- **Direction Artistique *Día de Muertos* Complète** (`/assets/kit-dia-de-muertos`) :
  - *Plaza Mayor* pavée avec tapis de sciure colorée (*alfombras de aserrín*), *Kiosco* central du procès, église paroissiale, quartier du *Panteón*, 7 maisons coloniales visitables à doubles portes battantes et autels *ofrenda* intérieurs, 3 sanctuaires périphériques à reliques d'alibi, guirlandes de *papel picado*, arches de *cempasúchil*, *xoloitzcuintli* et préparatifs évolutifs de la **Grande Fête** culminant lors de la révélation finale d'**El Libro de Almas**.
- **Deux Scripts d'El Velador** :
  - **Noyau Classique (7 rôles)** : *El Nahual*, *La Yerbera*, *El Embrujado*, *El Padre*, *El Curandero*, *La Adivina*, *El Charro*.
  - **Bible Complète (16 rôles)** : ajoute *La Lavandera*, *El Alguacil*, *El Panadero*, *El Veterano*, *El Alcalde*, *La Novicia*, *El Ermitaño*, *El Mártir* et *La Viuda*, avec *El Traspaso*, le *Faux-semblant* et *La Última Vela* des fantômes.

---

## Contrôles

| Touche | Action |
| :--- | :--- |
| **ZQSD / WASD** | Se déplacer |
| **Shift** | Courir (`6.3 m/s`) / *Shift + Clic G* : *El Traspaso* (El Nahual) |
| **E** | Interagir (portes, préparatifs de la fête, œilleton, carnets au sol, voter au Kiosco) |
| **F** | Saboter / arracher les pages d'un carnet au sol |
| **Clic Gauche** | Utiliser l'outil diégétique de son rôle |
| **Clic Droit** | Écouter aux murs et aux portes |
| **C** | Ouvrir le menu Parler / Murmurer aux habitants proches |
| **R** | Accuser officiellement un habitant (pendant le Procès) |
| **Tab** | Ouvrir le Carnet d'enquête & la grille de suspects |
| **Alt / V** | Maintenir le mode Chuchotement |
| **F5** | Accélérer vers la phase suivante (Solo / Hôte) |
| **Échap** | Fermer un panneau ou libérer/capturer la souris |

---

## Architecture Principale (`scripts/` & `scenes/`)

- [san_luto_data.gd](file:///Users/nicosinus/Downloads/Pétalo%20y%20Campana/scripts/san_luto_data.gd) — Profils des habitants, personnalités IA et stations de préparatifs du *Día de Muertos*.
- [velador_director.gd](file:///Users/nicosinus/Downloads/Pétalo%20y%20Campana/scripts/velador_director.gd) — *El Velador* & *El Libro de Almas* (16 rôles, score d'avantage dynamique, indices d'aube, conditions de victoire et Grimoire final).
- [voice_chat_system.gd](file:///Users/nicosinus/Downloads/Pétalo%20y%20Campana/scripts/voice_chat_system.gd) — Simulation du chat vocal par notifications HUD selon la distance, le murmure, l'occlusion physique et l'écoute aux portes.
- [san_luto_bot_brain.gd](file:///Users/nicosinus/Downloads/Pétalo%20y%20Campana/scripts/san_luto_bot_brain.gd) — IA comportementale et déductive des bots (navigation, routines de fête, bluffs, double-claims, murmures, carnets rédigés, actions nocturnes et procès).
- [trial_manager.gd](file:///Users/nicosinus/Downloads/Pétalo%20y%20Campana/scripts/trial_manager.gd) — Gestion complète du Procès sur le Kiosco (accusations, majorité stricte, égalités, *La Última Vela*, *La Novicia*, *El Mártir*, *La Viuda*).
- [role_actions_manager.gd](file:///Users/nicosinus/Downloads/Pétalo%20y%20Campana/scripts/role_actions_manager.gd) — Résolution serveur unifiée (joueurs & bots) des pouvoirs de jour et de nuit.
- [san_luto_world_builder.gd](file:///Users/nicosinus/Downloads/Pétalo%20y%20Campana/scripts/san_luto_world_builder.gd) & [house_colonial_san_luto.tscn](file:///Users/nicosinus/Downloads/Pétalo%20y%20Campana/scenes/house_colonial_san_luto.tscn) — Assemblage 3D du village de San Luto avec `/assets/kit-dia-de-muertos`.
- [greybox_hud.gd](file:///Users/nicosinus/Downloads/Pétalo%20y%20Campana/scripts/greybox_hud.gd) & [notebook_controller.gd](file:///Users/nicosinus/Downloads/Pétalo%20y%20Campana/scripts/notebook_controller.gd) — Interface *Día de Muertos*, flux vocal de proximité, dialogues, carnet de suspects et écran final du *Libro de Almas*.
