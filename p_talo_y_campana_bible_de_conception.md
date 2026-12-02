# Pétalo y Campana — Bible de Conception (San Luto)

> **Concept directeur :** *Pétalo y Campana* est un jeu de déduction sociale en vue à la première personne (3D) se déroulant dans le village isolé de **San Luto**, à l'esthétique *Día de los Muertos*. Les parties durent 20 à 25 minutes et reposent sur l'audio spatialisé avec occlusion physique, l'enquête par indices matériels (carnets, traces, outils) et des transitions par ellipses cinématographiques.

> **CONSIGNE ABSOLUE DE DIRECTION ARTISTIQUE (TEXTES 3D DIÉGÉTIQUES) :** Il est formellement interdit de placer dans le monde 3D du texte qui ne soit pas physiquement justifié par un support réel du décor, **à la seule et unique exception du nom du joueur au-dessus de son personnage**. Aucun nom de lieu, aucun nom d'item, aucune invite `[E]` ni aucun tag d'état ne doit flotter en 3D. Les seuls textes présents dans le décor doivent reposer à plat (`BILLBOARD_DISABLED`) sur un véritable support matériel : **plaques nominatives en céramique sur les façades des maisons des joueurs** et **plaques nominatives physiques associées à chaque cierge sur *La Gran Ofrenda*** pour le vote.

## 1. Univers, Lieu & Terminologie Globale

| Terme officiel | Identifiant technique | Définition et rôle dans le jeu |
| :--- | :--- | :--- |
| **San Luto** | `village_greybox.tscn` | Le village isolé où se déroule la partie : 7 maisons disposées en anneau pour le prototype (jusqu'à 15 maisons en jeu complet, rayon ~25 m, espacement 6–8 m), une place centrale (~18 m de diamètre) avec estrade/billot, et 3 maisons abandonnées en périphérie. |
| **El Velador** | `VeladorDirector` | L'intelligence serveur qui orchestre la partie. Il distribue les rôles, maintient la vérité absolue et équilibre dynamiquement les informations altérées (poison, délire). |
| **El Libro de Almas** | `libro_de_almas` | Base de données secrète hébergée uniquement sur le serveur (vrai rôle, rôle apparent, état vivant/mort, empoisonnement, protection, tir utilisé, maison assignée). Jamais répliquée en bloc aux clients. |
| **Los Vecinos** | Camp `"VECINOS"` | Le camp majoritaire des habitants de San Luto. Leur objectif est d'identifier et d'éliminer *El Nahual*. |
| **Los Perdidos** | Catégorie Paria | Habitants du camp de *Los Vecinos* dont la condition particulière gêne leur propre camp (*El Embrujado*, *El Peón*, *El Ermitaño*, *El Mártir*). |
| **Los Profanos** | Catégorie Acolyte | Complices humains servant *El Nahual* (*La Yerbera*, *El Sacristán*, *La Viuda*, *El Hacendado*). Ils gagnent avec lui et peuvent hériter de son rôle. |
| **El Nahual** | Camp `"NAHUAL"` | Créature métamorphe du folklore mésoaméricain. Cible principale du village ; il tue la nuit et usurpe l'identité sociale des vivants. |
| **El Traspaso** | `_handle_traspaso()` | Transfert d'esprit : *El Nahual* se sacrifie volontairement la nuit pour transmettre son rôle à un *Profano* vivant. |
| **La Última Vela** | `ultima_vela_used` | Unique droit de vote conservé par un joueur mort (fantôme) lors d'un procès. Une fois sa bougie consumée, sa voix est définitivement coupée pour le reste de la partie. |
| **Faux-semblant** | `faux_semblant_peer_id` | Un membre innocent de *Los Vecinos* (hors *La Adivina*) tiré au sort au début de la partie : l'astrolabe de *La Adivina* le détecte à tort comme étant *El Nahual*. |

## 2. Le Casting Complet (22 Rôles) & Gameplay Individuel

Le jeu complet rassemble **22 personnages** répartis en quatre catégories : 13 *Vecinos*, 4 *Perdidos*, 4 *Profanos* et 1 *Nahual*.

### A. Les 7 Rôles du Prototype (Noyau LAN)

Dans une partie de 7 joueurs, ces 7 rôles sont distribués. Seuls 4 rôles apparents (*El Nahual*, *La Yerbera*, *El Curandero*, *La Adivina*) voient leur porte déverrouillée la nuit.

| Rôle & Camp | Phase active | Outil & Retour diégétique | Capacité et gameplay individuel |
| :--- | :--- | :--- | :--- |
| **El Nahual** (*El Nahual*) | Nuit (1 action/nuit) | Dague / Fiole. Flash doré si repoussé par *El Curandero*. | Vise un habitant vivant la nuit (Clic Gauche) pour le tuer et le faire basculer en fantôme. Maintenir **Shift + Clic Gauche** dans le vide déclenche *El Traspaso*. Peut voler des outils d'alibi dans les maisons abandonnées et saboter les carnets au sol. |
| **La Yerbera** (*Los Profanos*) | Nuit (1 action/nuit) | Fiole de décoction. Effet silencieux côté cible. | Vise un habitant vivant la nuit pour l'empoisonner jusqu'à la nuit suivante. Les pouvoirs et lectures d'information de la cible sont altérés. Si *El Nahual* déclenche *El Traspaso*, elle devient le nouvel *El Nahual*. |
| **El Embrujado** (*Los Perdidos*) | Passif (Jour ou Nuit) | Outil du rôle factice (*Padre* ou *Adivina*). | Ignore son vrai rôle : il reçoit le rôle apparent et l'outil d'*El Padre* ou de *La Adivina*. Ses résultats sont systématiquement soumis à l'altération dynamique d'*El Velador*. |
| **El Padre** (*Los Vecinos*) | Jour | Médaillon / Chapelet. Lueur bleue (0), ambre (1) ou rouge brûlant (2). | Active son médaillon en plein jour pour connaître le nombre de ses deux voisins vivants immédiats (dans l'anneau des maisons) appartenant au camp d'*El Nahual*. |
| **El Curandero** (*Los Vecinos*) | Nuit (1 action/nuit) | Sac de pétales / Encensoir. Ligne orange émissive devant la porte. | Vise la porte d'une maison (autre que la sienne) la nuit pour tracer une barrière de pétales de *cempasúchil*. Protège le propriétaire contre l'attaque d'*El Nahual*. Ses pas nocturnes laissent des pétales orange au sol. |
| **La Adivina** (*Los Vecinos*) | Nuit (1 action/nuit) | Astrolabe / Miroir. Rotation rapide + violet (positif) ; lente + vert (négatif). | Verrouille successivement deux habitants vivants distincts. L'astrolabe réagit positivement si au moins l'un des deux est *El Nahual* ou le *Faux-semblant*. |
| **El Charro** (*Los Vecinos*) | Jour ou Procès (1 fois/partie) | Arbalète / Revolver. Traînée argentée visible par tous. | Dispose d'une unique balle d'argent. S'il tire sur *El Nahual* (et n'est pas altéré), *El Nahual* meurt sur-le-champ et *Los Vecinos* remportent immédiatement la partie. Sinon, le tir échoue sans tuer la cible. |

### B. Les 15 Rôles Complémentaires (Jeu Complet)

| Rôle & Camp | Phase active | Outil & Mécanique diégétique en 3D |
| :--- | :--- | :--- |
| **La Lavandera** (*Los Vecinos*) | Aube 1 | Trouve un linge brodé chez elle : lui révèle que **1 joueur parmi 2** possède un rôle précis de *Vecino*. |
| **El Archivista** (*Los Vecinos*) | Aube 1 | Consulte le registre paroissial : apprend que **1 joueur parmi 2** est un *Perdido* précis (ou qu'il n'y en a aucun). |
| **El Alguacil** (*Los Vecinos*) | Aube 1 | Relève une trace maudite : apprend que **1 joueur parmi 2** est un *Profano* précis. |
| **El Panadero** (*Los Vecinos*) | Aube 1 | En livrant le pain, il sait **combien de paires de joueurs du camp du Nahual** occupent deux maisons adjacentes sur l'anneau du village. |
| **El Sepulturero** (*Los Vecinos*) | Nuit | Inspecte le cercueil du joueur exécuté au procès du jour pour lire son **vrai rôle** (si le corps n'est pas altéré). |
| **El Campanero** (*Los Vecinos*) | À sa mort (Nuit) | S'il est tué par *El Nahual* durant la nuit, son dernier regard spectral avant l'aube lui permet de désigner un joueur et de connaître son **vrai rôle**. |
| **La Novicia** (*Los Vecinos*) | Procès (1 fois) | Porte un cierge béni : la première fois qu'elle est accusée au procès par un *Vecino*, **l'accusateur est immédiatement exécuté** à sa place et le procès s'arrête. |
| **El Veterano** (*Los Vecinos*) | Passif (Nuit) | Porte un scapulaire en fer sous sa veste : **immunisé** contre l'attaque nocturne d'*El Nahual* (l'attaque échoue silencieusement ou provoque un bruit métallique). |
| **El Alcalde** (*Los Vecinos*) | Passif (Procès / Nuit) | S'il ne reste que **3 vivants** et qu'aucune exécution n'a lieu, *Los Vecinos* gagnent. Si *El Nahual* l'attaque la nuit, *El Velador* peut dévier la mort sur un autre habitant. |
| **El Peón** (*Los Perdidos*) | Nuit & Procès | Chaque nuit, il lie son ruban à la porte d'un « maître ». Lors du procès, **il ne peut poser sa main sur le billot (voter) que si son maître vote également**. |
| **El Ermitaño** (*Los Perdidos*) | Passif | Sa maison empeste le soufre et la cendre : **il peut apparaître comme membre du camp du Nahual** (ou comme le Nahual lui-même) sur le médaillon d'*El Padre*, l'astrolabe de *La Adivina* ou les indices d'*El Alguacil*. |
| **El Mártir** (*Los Perdidos*) | Passif (Procès) | Si le village l'exécute au procès, la malédiction se referme immédiatement sur San Luto : **le camp d'El Nahual gagne sur-le-champ**. |
| **El Sacristán** (*Los Profanos*) | Nuit | Possède un double des clés de la sacristie : la nuit, il peut ouvrir **El Libro de Almas** pour voir les vrais rôles et statuts de tout le village. Il peut aussi apparaître comme innocent aux outils d'enquête. |
| **La Viuda** (*Los Profanos*) | Passif (Procès) | S'il reste **5 joueurs vivants ou plus** lorsque *El Nahual* est exécuté, elle hérite automatiquement de la malédiction et devient le nouveau **Nahual** sans déclencher de victoire des Vecinos. |
| **El Hacendado** (*Los Profanos*) | Mise en place | Effet passif de distribution : sa présence dans la partie remplace **2 Vecinos par 2 Perdidos** supplémentaires dans le tirage d'*El Velador*, brouillant les déductions. |

### C. Équilibrage par taille de partie (7 à 15 joueurs)

| Configuration | Los Vecinos | Los Perdidos | Los Profanos | Architecture San Luto |
| :--- | :--- | :--- | :--- | :--- |
| **7 joueurs** (Prototype) | 5 (ou 4) | 0 (ou 1) | 1 (+ 1 Nahual) | Anneau de 7 maisons |
| **8 à 10 joueurs** | 5 à 7 | 1 à 2 | 1 à 2 (+ 1 Nahual) | Anneau de 8 à 10 maisons |
| **11 à 15 joueurs** | 7 à 9 | 2 | 2 à 3 (+ 1 Nahual) | Anneau agrandi (12–15 maisons) |

## 3. Gameplay Général & Systèmes Physiques

### Audio spatialisé, occlusion et espionnage

La communication vocale repose sur l'architecture physique du village (murs et portes d'épaisseur minimale `0.3 m` placés sur la `Collision Layer 1`) :

* **Portée normale (`12 m`) :** Permet de converser sur la place ou d'une maison à l'autre. Traverser un mur ou une porte atténue et étouffe la voix via un raycast d'occlusion.
* **Chuchotement (`2.5 m` — `Alt` / `V`) :** Restreint la portée aux interlocuteurs immédiats. L'espacement de 6 à 8 m entre maisons empêche d'entendre un chuchotement depuis la maison voisine.
* **Écoute aux murs (`Clic Droit`) :** Collé à un mur ou une porte (raycast `1.2 m`), le joueur réduit l'atténuation d'occlusion pour espionner une conversation à l'intérieur.

### Carnet diégétique et enquête matérielle

* **Le Carnet personnel (`Tab`) :** Consultable en main (rendu sur un objet 3D), il permet de consigner ses déductions. À la fermeture, le texte (limité à 1 500 caractères) est synchronisé sur le serveur.
* **Dépôt sur le cadavre & Sabotage :** Lorsqu'un joueur est tué la nuit, son carnet tombe au sol à sa position. N'importe quel vivant peut le lire (`[E]`), mais un joueur vivant peut aussi choisir d'en arracher les pages (`[F]`) pour détruire les preuves.
* **Traces environnementales nocturnes :** Tout joueur vivant circulant dehors la nuit laisse une trace au sol tous les `2.5 m` (plafond de 80 traces/nuit) : *boue sombre* pour tous les rôles, *pétales orange* pour *El Curandero*. Elles restent visibles toute la journée suivante puis s'effacent à la nuit d'après.
* **Maisons abandonnées & Outils d'alibi :** Trois maisons non verrouillées en périphérie contiennent des outils ramassables (`[E]`) permettant à *El Nahual* ou *La Yerbera* de s'équiper d'un alibi visuel crédible.
* **Œilleton nocturne (`[E]`) :** Chaque maison dispose d'un point d'observation vers l'extérieur (champ de vision restreint à 45°) pour guetter les silhouettes dans le brouillard sans sortir.

### État spectral (Les Fantômes)

Un joueur tué la nuit ou exécuté au procès devient un fantôme : la gravité est désactivée, sa collision avec la `Layer 1` est coupée (il traverse les portes) et il se déplace à vitesse constante (`5.5 m/s`). Il ne peut plus utiliser d'outil, ouvrir de porte ni saboter de carnet, mais il continue d'observer le village et de parler jusqu'à ce qu'il consomme *La Última Vela*.

## 4. Boucle de Gameplay, Phases & Ellipses

| Phase / Ellipse | Transition & Ambiance | Déroulement et règles actives |
| :--- | :--- | :--- |
| **1. Aube** *(Dawn)* | Lever du jour continu (~15 s). Brouillard volumétrique de `0.18` à `0.01`. | Les rôles nocturnes encore dehors doivent regagner leur maison avant d'être pris en flagrant délit. Les cadavres, carnets au sol, barrières de pétales et traces de boue deviennent visibles. |
| **2. Jour** *(Day)* | Lumière du jour, toutes les portes sont déverrouillées. | Enquête libre, discussions de groupe ou chuchotées, examen des traces et des carnets. *El Padre* peut consulter son médaillon ; *El Charro* peut tirer sa balle d'argent. |
| **Ellipse 1** *(Vers le Procès)* | Sonnerie du glas + fondu au noir. Téléportation sur la place centrale. | Tous les joueurs sont placés en demi-cercle autour de l'estrade centrale et du billot. |
| **3. Procès** *(Trial)* | Rassemblement sur la place de San Luto. | Les vivants peuvent accuser un autre vivant (1 accusation max/jour par joueur ; 1 mise en accusation max/jour par cible). L'accusé est téléporté sur l'estrade. Les joueurs posent/retirent leur main sur le billot (`[E]`) pour voter. *El Charro* peut encore tirer. |
| **Ellipse 2** *(Vers la Nuit)* | Sonnerie du glas + fondu au noir. Résolution de l'exécution. | Le condamné en tête est exécuté (passe fantôme) et les conditions de victoire sont vérifiées. Si la partie continue, tous les joueurs sont téléportés dans leur maison respective. |
| **4. Nuit** *(Night)* | Brouillard dense (`0.18`). Effacement des traces et statuts de la nuit précédente. | Portes verrouillées pour les non-nocturnes (accès à l'œilleton). Les rôles nocturnes sortent agir (aller-retour calibré sur 25–30 s). Chaque rôle nocturne dispose d'une unique action par nuit. |

## 5. Conditions de Fin de Partie

* **Victoire de LOS VECINOS :**
  * *El Nahual* est exécuté à la fin du Procès (sans transfert via *El Traspaso* ni relève par *La Viuda*) ; **OU**
  * *El Nahual* est abattu en plein jour/procès par le tir non altéré d'*El Charro* ; **OU**
  * *El Nahual* se sacrifie (*El Traspaso*) alors qu'aucun *Profano* n'est vivant ; **OU**
  * Il ne reste que **3 vivants** dont *El Alcalde* (non altéré) et aucune exécution n'a lieu.

* **Victoire d'EL NAHUAL :**
  * À l'issue d'une exécution ou d'une nuit, il ne reste plus que **2 joueurs vivants ou moins** dans San Luto alors qu'*El Nahual* est toujours en vie ; **OU**
  * Le village exécute *El Mártir* (non altéré) au procès.

## 6. Matrice des Interactions & Cas de Figures Possibles

### A. Équilibrage dynamique d'El Velador (Rôles altérés)

Un joueur est considéré comme **altéré** (`_is_altere()`) s'il est empoisonné par *La Yerbera* **ou** si son vrai rôle est *El Embrujado*. Pour toute lecture d'information altérée, *El Velador* calcule un score d'avantage des Vecinos :

`Score = (Vecinos vivants - 2 * Camp Nahual vivants) + 0.5 * (Padre et Adivina vivants)`

* Si `Score >= 0` (avantage aux Vecinos ou équilibre) : *El Velador* renvoie délibérément une **fausse information** (un autre chiffre parmi `0, 1, 2` pour *El Padre* ; le résultat inversé pour *La Adivina*).
* Si `Score < 0` (avantage au camp d'*El Nahual*) : *El Velador* peut renvoyer la **vraie information** afin de maintenir la tension dramatique.

### B. Interactions entre rôles et cas limites

| Situation / Cas de figure | Résolution exacte côté serveur et retour client |
| :--- | :--- |
| **La Yerbera empoisonne El Padre** | Le médaillon fonctionne normalement en apparence, mais le chiffre (0, 1 ou 2) est soumis à l'algorithme d'altération d'*El Velador* jusqu'à la nuit suivante. |
| **La Yerbera empoisonne La Adivina** | L'astrolabe oscille normalement, mais le résultat booléen est inversé par *El Velador* si le score d'avantage est `>= 0`. |
| **La Yerbera empoisonne El Curandero** | La barrière de pétales apparaît visuellement devant la porte, mais la protection n'est **pas** enregistrée dans *El Libro de Almas*. Si *El Nahual* attaque cette cible, elle meurt. |
| **La Yerbera empoisonne El Charro** | Le tir consomme la balle unique (`tir_utilise = true`) et affiche la traînée argentée, mais échoue systématiquement, même si la cible est *El Nahual*. |
| **La Yerbera empoisonne El Nahual ou elle-même** | Aucun effet négatif sur la capacité de meurtre d'*El Nahual* (qui ne vérifie pas `_is_altere()`). Le poison reste actif dans le registre mais n'empêche pas l'attaque. |
| **El Curandero tente de se protéger lui-même** | Action refusée par le serveur (`target_peer_id == sender_id`). Son action nocturne n'est pas consommée ; il doit choisir une autre maison. |
| **El Nahual attaque une cible protégée par El Curandero** | L'attaque échoue, la cible survit, l'action nocturne d'*El Nahual* est consommée et un flash doré bref (`nahual_repelled`) éclaire la scène. |
| **El Nahual déclenche El Traspaso (Yerbera vivante)** | *El Nahual* meurt (passe fantôme, dépose son carnet). *La Yerbera* vivante hérite immédiatement du vrai rôle et du rôle apparent `NAHUAL` et reçoit le signal `traspaso_triggered`. |
| **El Nahual déclenche El Traspaso (Yerbera morte)** | *El Nahual* meurt sans aucun successeur disponible. Aucun Nahual ne reste en vie : *Los Vecinos* remportent la partie. |
| **La Adivina cible le Faux-semblant** | Si *La Adivina* n'est pas altérée, l'astrolabe réagit positivement (faux positif structurel), même si aucun des deux joueurs visés n'est *El Nahual*. Viser deux fois la même cible est bloqué. |
| **El Padre avec un voisin mort** | Le comptage ignore les maisons dont le propriétaire est mort et saute au prochain **voisin vivant** dans chaque sens (horaire et anti-horaire) autour de l'anneau. |
| **El Charro tire sur un innocent ou a déjà tiré** | Si le tir est déjà utilisé, l'action est ignorée. S'il tire sur un innocent, la balle est perdue, la traînée argentée reste grise et la cible reste en vie. |
| **Procès : Majorité et Égalité des votes** | La majorité requise est `ceil(vivants / 2)`. Un nouvel accusé doit atteindre la majorité **et** dépasser strictement le score du condamné en tête. En cas d'égalité exacte, le condamné en tête est annulé (personne n'est exécuté). |
| **Procès : Fantôme et La Última Vela** | Un fantôme peut poser/retirer sa main librement pendant le vote en cours. S'il laisse sa main à la clôture du vote, *La Última Vela* est consumée définitivement et sa voix est coupée (`is_muted_ghost = true`). |
| **Procès : Accusations multiples** | Un mort ne peut ni accuser ni être accusé. Un vivant ne peut accuser qu'une fois par jour et ne peut être accusé qu'une fois par jour. Lancer une nouvelle accusation clôt automatiquement le vote précédent. |
| **Sabotage d'un carnet au sol** | Tout joueur vivant peut arracher les pages d'un carnet au sol (`[F]`), le détruisant pour tous les clients. Un fantôme ne peut pas saboter un carnet. |
| **La Novicia accusée au procès** | Si le tout premier accusateur de *La Novicia* est un *Vecino* (non altéré), l'accusateur est exécuté immédiatement et le procès prend fin. Si l'accusateur est un *Perdido*, un *Profano* ou *El Nahual*, rien ne se passe et le vote suit son cours normal. |
| **El Nahual attaque El Veterano ou El Alcalde** | Contre *El Veterano* (non altéré), l'attaque échoue sans faire de mort. Contre *El Alcalde* (non altéré), *El Velador* peut rediriger la mort sur un autre habitant vivant. |
| **Exécution d'El Nahual avec La Viuda vivante** | S'il reste **5 vivants ou plus** au moment de l'exécution (avant le retrait du condamné), *La Viuda* (non altérée) devient automatiquement le nouvel *El Nahual* et la partie continue. À 4 vivants ou moins, *Los Vecinos* gagnent. |
| **El Ermitaño & El Sacristán face aux outils d'enquête** | *El Velador* peut faire apparaître *El Ermitaño* comme membre du camp d'*El Nahual* (faux positif) et *El Sacristán* comme *Vecino* innocent (faux négatif) sur les outils d'information. |
| **El Peón au moment du vote** | Si son maître ne pose pas sa main sur le billot (ou la retire), le vote d'*El Peón* est invalidé côté serveur. |