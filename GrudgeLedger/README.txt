GRUDGE LEDGER · 0.70.0

Un carnet six fois plus léger, sans rien perdre. Chaque combat garde tout ce qu’il gardait : les 64 derniers coups, le récapitulatif de votre mort, votre équipement et celui de l’adversaire. Mais les noms, les sorts et les équipements qui revenaient à chaque ligne ne sont plus écrits qu’une fois. Mesuré sur 3 000 combats d’essai : 52 Mo de sauvegarde avant, 9 Mo après. Le jeu a donc bien moins à lire à chaque connexion, et votre carnet prend moins de mémoire.

Les combats des séances précédentes sont rangés tout seuls, peu à peu, après la connexion et jamais pendant un combat. Chaque combat est relu après son rangement et comparé à l’original : s’il ne revient pas identique, il reste tel quel. Les pages, le détail des combats, le rapport de mort et son export montrent exactement la même chose qu’avant.

Gardez cette version : une version plus ancienne de Grudge Ledger ne sait pas lire les combats rangés (ils restent dans votre carnet, intacts, mais leur détail ne s’affiche pas).

Version 0.69.0

Plus léger en jeu. En combat et en raid, l’addon ne crée presque plus de mémoire à jeter : environ 7 Ko par seconde au lieu de 360 à 500. Les primes de la guilde ne sont recalculées que quand elles changent, et le rattrapage à la connexion ne fait plus saccader le jeu. Le partage des fiches de guilde pose moins souvent la même question à tout le monde.

Guilde. Dans les réponses aux connexions, les primes passent avant les fiches de guilde : le relais et les totaux arrivent en entier. Vos propres primes partent à la connexion même quand la file d’envoi est chargée. Un relais n’est plus envoyé deux fois. Le retrait d’une fiche de guilde est renvoyé aux connexions pendant 38 jours.

Solidité. Une sauvegarde abîmée (archive des primes, historique des étiquettes, fiche illisible) ne bloque plus l’addon : la partie abîmée est mise de côté et le reste fonctionne. Un message mal formé, d’un ami ou de la guilde, est ignoré et noté dans /gl debug au lieu d’afficher une erreur. Un nombre invalide envoyé par un ami n’entre plus dans votre carnet.

Rien ne change dans les messages entre joueurs : une guilde où tout le monde n’a pas encore la 0.69.0 fonctionne comme avant.

Version 0.68.1

Les fiches de l’Armurerie se renouvellent toutes seules. Tous les trois jours, Grudge Ledger arrive sur CurseForge avec des fiches fraîches : il suffit d’appuyer sur « Mettre à jour » dans l’application CurseForge. Quand vos fiches ont plus de dix jours, l’addon vous le rappelle une fois par jour dans la discussion. À trente jours, elles ne sont plus montrées (règle de Blizzard) et l’addon vous dit pourquoi.

Version 0.68.0

L’équipement, les talents et les caractéristiques de vos ennemis, livrés avec l’addon. Le jeu refuse de les montrer et un addon n’a pas accès à internet : un dossier par région (Europe, Amériques, Corée, Taïwan) est donc installé à côté de Grudge Ledger, avec les fiches publiques de l’Armurerie des joueurs qui ont le plus de victoires honorables. Le jeu ne charge que celui de votre région. Il n’y a rien à lancer. Ouvrez la fiche d’un joueur : s’il en fait partie, tout y est, avec la date du relevé. La silhouette de sa fiche porte ce qu’on voit de lui en jeu, transmogrification comprise.

Ces fiches viennent de l’API officielle de Blizzard. Une fiche est montrée trente jours au plus après sa lecture : chaque version en apporte de nouvelles. Elles ne sont ni écrites dans votre carnet ni envoyées à votre guilde. Un joueur qui n’en fait pas partie s’affiche comme avant. L’Europe a le plus de fiches. Les autres régions en ont moins pour l’instant, et chaque version en ajoute.

Vos gestes, à votre façon. La page Raccourcis des réglages est refaite : 32 gestes au choix, et pour chacun son effet sur votre avis (+1, −1, +1 pour votre faction et −1 pour l’autre, ou aucun), son icône, et sa place sur le bouton de gauche ou de droite. Un bisou ironique peut donc compter −1, et un crachat laisser la place à une moquerie ou à un bras d’honneur. La règle vaut pour le bouton comme pour la commande tapée dans la discussion (/kiss, /bisou). Les avis déjà notés ne changent pas.

Un clic droit sur un bouton de geste ouvre cette page. Les trois boutons peuvent aussi recevoir une touche, dans les raccourcis clavier du jeu, rubrique AddOns.

Redémarrez le jeu après l’installation (nouveaux fichiers).

Version 0.67.0

Les tueurs de la guilde, connus de toute la guilde. Dès qu’un joueur tue un membre, sa fiche est partagée sans avis de recherche ni fiche de guilde à créer : race, classe, niveau, guilde, l’avis de ceux qui l’ont combattu et leurs derniers combats contre lui, plus l’équipement, les talents et les statistiques quand un membre les possède. L’affiche prend sa tête et sa tenue dès que la fiche arrive.

Le jeu refuse de montrer l’équipement et les talents d’un ennemi, même à celui qui le combat. Ils viennent de l’Armurerie de Blizzard, par le compagnon, un programme à part qui n’est pas dans l’addon : il suffit qu’un membre de la guilde l’utilise pour que les autres reçoivent ces fiches.

Les fiches partent avec vos combats : la case « Partager mes victoires et morts avec ma guilde » les arrête, la case « Partager mes faits datés et mon avis de guilde » arrête votre avis et vos combats datés. Ceux qui envoient et ceux qui reçoivent doivent avoir la 0.67.0.

Version 0.66.2

Les ennemis de la guilde ont un visage. Un tueur que seul un autre membre avait croisé était affiché avec l’icône de l’addon : la guilde dit son nom, pas son apparence. L’addon demande maintenant sa race, son sexe et sa classe au jeu et montre une tête de cette race, avec l’icône de sa classe. C’est une tête type, pas son vrai visage : celui-ci n’est connu qu’en le croisant. La réponse peut prendre quelques secondes ; l’icône de l’addon reste si le jeu ne connaît pas ce joueur. Il en va de même pour la cible d’une prime.

Version 0.66.1

Un sort lancé sur un autre n’est plus annoncé comme lancé sur vous. Un ennemi qui vous avait ciblé, puis lançait un sort sur un monstre, déclenchait l’alerte « Vous cible et lance un sort » : le jeu annonce le sort avant le changement de cible. L’addon vérifie maintenant, un instant après le début du sort, que l’ennemi vous a toujours pour cible. Un sort déjà commencé sur un autre quand l’ennemi vous sélectionne ne compte pas non plus.

Version 0.66.0

Un ennemi vous cible. Quand un joueur ennemi que vous pouvez voir vous prend pour cible, une alerte le dit, avec son niveau, sa classe, sa guilde et vos morts contre lui. S’il commence à lancer un sort, l’alerte change et affiche le nom du sort quand le jeu le donne. Chaque étape a son propre son, celui que le jeu utilise quand un boss vous vise. Le bouton « Appel à l’aide » prévient votre guilde et vos amis de ce joueur ; hors combat, un clic sur l’alerte le cible.

Une seule annonce de chaque par joueur et par rencontre, trois au plus par demi-minute dans une foule, rien pour un joueur noté ami ni pour celui que vous combattez déjà. À couper dans les réglages, page Alertes : « Un ennemi me cible ».

Ce que le jeu ne permet pas : il faut que la barre de nom du joueur soit visible (ou l’avoir pour cible, en focalisation ou sous la souris), un sort instantané ne s’annonce pas, et l’addon sait que l’ennemi vous cible et lance un sort, pas que ce sort est pour vous.

Redémarrez le jeu après l’installation (nouveau fichier).

Version 0.65.1

Primes : les décisions de l’auteur arrivent même quand il est hors ligne. Le gagnant désigné, le retrait, le renouvellement, la consigne modifiée et la prime qui en remplace une autre vous sont transmis par les autres membres de la guilde à votre connexion. Avant, il fallait être connecté en même temps que l’auteur : un chasseur pouvait poursuivre une prime déjà retirée, et un payeur ignorer qu’il devait de l’or. Si l’auteur dit ensuite autre chose, c’est sa parole qui compte. La réception d’un paiement n’est toujours confirmée que par celui qui l’a reçu.

Ceux qui transmettent et ceux qui reçoivent doivent avoir la 0.65.1.

Version 0.65.0

Signaler un bug ou donner son avis. Le bouton « ! », à côté des réglages dans chaque livre (ou /gl bug), ouvre deux liens à copier : Ctrl+C, puis Ctrl+V dans votre navigateur. Pour un avis, une idée ou une question, la page CurseForge de l’addon. Pour un bug, GitHub, déjà sélectionné : la page de signalement s’ouvre remplie avec ce qu’il faut pour chercher (versions, écran, classe, niveau, zone, dernières erreurs) et aucun nom de joueur. Il ne reste qu’à écrire ce qui s’est passé. Un compte GitHub, gratuit, est nécessaire : le jeu n’autorise aucun addon à envoyer un message sur Internet ni à ouvrir votre navigateur.

Version 0.64.2

Cette version corrige ce qui ne fonctionnait pas, sans rien dire, dans les précédentes. Tout l’addon a été relu contre le vrai fonctionnement de Forever.

Combats. Une attaque à laquelle vous survivez est enfin notée : avant, seules vos morts et vos victoires l’étaient. L’addon sait de nouveau qui a frappé le premier, donc un joueur que vous avez attaqué et qui se défend n’est plus compté comme un agresseur, et les pages Initiative et Revanche se remplissent. Le récapitulatif de mort montre les coups reçus, même si vous avez lancé un sort pendant le combat. Une mort sans coup fatal connu est annoncée à la guilde sous le nom de celui qui vous a fait le plus mal. Un joueur que vous avez frappé et qu’un membre de votre groupe achève compte comme votre victoire. L’équipement et les talents que vous portiez à chaque combat sont de nouveau enregistrés.

Alertes. Une alerte peut s’afficher et se fermer en combat même après une première alerte hors combat. Un clic sur une bannière (prime remportée, revanche, bon groupe) fait ce qu’elle annonce au lieu de cibler le joueur de l’alerte précédente. Le portrait animé ne reste plus vide.

Guilde. Un membre est reconnu quelle que soit la façon dont le jeu écrit son nom. Un appel à l’aide part même juste après l’alerte du même ennemi, et un deuxième appel est bien entendu. Le gagnant d’une prime est désigné même si la nouvelle est d’abord passée par un autre membre. Les totaux du face-à-face de la guilde arrivent à ceux qui se connectent, et deux connexions rapprochées reçoivent chacune tout le rattrapage. Les fiches de guilde ne sont plus refusées quand vous ne connaissez que le prénom du joueur. Si votre personnage principal a quitté la guilde, l’avis de vos autres personnages compte de nouveau.

Interface. Le menu du clic droit sur un ami Battle.net a ses entrées. Les affiches des ennemis de la guilde montrent le visage des joueurs de votre carnet. Les couleurs de qualité apparaissent sur la page Équipement. « Retour » sur la fiche d’un joueur hors de votre carnet revient au livre. La liste « Choisir la cible » suit le joueur que vous ciblez. Les textes trop longs rétrécissent au lieu d’être coupés.

Mettez la guilde et vos amis à jour : les appels à l’aide rapprochés et le rattrapage des connexions demandent la 0.64.2 des deux côtés.

Version 0.64.1

Vos amis sont enfin reconnus. Sur Forever, les amis sont ceux de Battle.net, y compris ceux ajoutés par le nom de leur personnage : l’addon ne lisait que l’ancienne liste du jeu et n’en trouvait aucun. Il lit maintenant les deux, joint chaque ami par Battle.net ou par chuchotement selon ce qui répond, et le reconnaît quel que soit son royaume ou le personnage qu’il joue. Un appel à l’aide part avant les autres messages. Seuls les amis de votre faction reçoivent vos nouvelles.

Vous et vos amis devez avoir la 0.64.1 : une version plus ancienne ne reconnaît pas ses amis et ne répond pas.

Version 0.64.0

Vos amis, même hors de votre guilde. Ceux de votre liste d’amis qui ont l’addon reçoivent vos victoires, vos morts et vos appels à l’aide, et vous les leurs. Le livre Relations a une nouvelle page, le Journal des amis : leurs combats, avec les mêmes listes, recherche et filtres que le Journal de guilde, et le nombre de vos amis qui ont l’addon. Un joueur qui a tué un de vos amis déclenche l’alerte Tueur d’ami quand vous le croisez. Le bouton cor s’appelle maintenant Appel à l’aide : il prévient votre guilde et vos amis. Deux cases dans les réglages, page Relations et JcJ : partager avec mes amis, et leurs nouvelles dans la discussion.

Chaque ami reçoit son propre message : le jeu ne permet pas d’écrire à plusieurs amis d’un coup en dehors de la guilde. Un ami hors ligne ne reçoit rien et ne rattrape rien. Les primes restent celles de la guilde.

Version 0.63.1

Une version publique sans outils de test. Les commandes qui servaient aux essais et aux mesures (/gl test, /gl apercu, /gl avis, /gl carte, /gl sonde, /glprobe) ne font plus partie de l’addon : elles passent dans un petit addon à part, réservé au développement.

Victoires en groupe. Un joueur que vous avez frappé pendant qu’il se battait contre un membre de votre groupe compte comme votre victoire quand ce membre l’achève, même s’il ne vous a jamais visé. Le coup fatal du familier d’un membre du groupe compte aussi.

Portrait animé. Quand le joueur est en vue, le médaillon de l’alerte montre son personnage qui bouge, et non plus une image fixe. Le carré qui apparaissait autour du portrait au survol a disparu.

Alertes nettes en 4K. Les cadres des alertes, le bandeau du montant et les ornements gardent toute la résolution de leurs dessins.

Une mort, un tueur. Quand le jeu ne nomme le coup fatal qu’un instant après votre mort, les autres attaquants, qui la partageaient faute de mieux, la rendent et gardent leur agression. Le totem ou le gardien d’un joueur qui achève votre adversaire n’est plus pris pour un monstre.

Joueurs jugés par la guilde. L’alerte d’un ennemi que seuls vos collègues ont jugé reste ses six secondes au lieu de disparaître aussitôt ; celle d’un ami de vos collègues ne clignote plus et ne sonne qu’une fois.

Guilde. Si « Afficher les membres hors ligne » est décoché dans la fenêtre de guilde, les membres hors ligne ne sont plus pris pour des membres partis : leurs combats restent sur la carte et dans l’alerte Tueur de guilde.

Sécurité de guilde, sans gêner personne. Un membre ne peut plus parler pour un autre dans l’avis de la guilde sur les autres guildes : votre addon rétablit votre ligne dès qu’elle a été contrefaite. Les fiches de guilde ne font plus envoyer un message à chaque membre pour chaque nouvelle fiche, une même demande répétée n’obtient plus qu’une réponse par minute, et le compte des soutiens d’une fiche ne se laisse plus gonfler. Un membre ne peut plus remplir les sauvegardes des autres avec ses avis (2 000 au plus) ni les faire ralentir par des messages coûteux.

Primes : victoire tardive signalée. Si la victoire retenue pour une prime est arrivée longtemps après l’heure qu’elle annonce, alors que celle d’un autre chasseur était déjà là, le commanditaire et les payeurs qui l’ont vu en sont prévenus une fois dans la discussion. Rien n’est bloqué : une déconnexion l’explique souvent.

Avis de guilde : une voix par membre entendu. La ligne d’un membre qui n’a jamais lancé l’addon garde ses combats dans le calcul, mais ne compte plus comme une voix pour ou contre : il n’aurait pas pu démentir une ligne inventée à son nom. Dès que son addon parle, sa voix compte.

Une seule fiche de guilde. L’ancien formulaire Guildes a disparu : le bouton Guilde de la fiche d’un joueur, le menu Guilde : gérer / ajouter une note et la commande /gl guilde ouvrent la fiche de la guilde dans le livre, avec votre avis et votre note à son pied. Sans guilde ciblée, /gl guilde ouvre le livre Guilde. L’ancienne fenêtre des classements, déjà remplacée par le livre Relations, est retirée elle aussi.

Plus léger en jeu. Moins de travail à chaque changement de vie en combat et en raid, à chaque joueur connu en vue, à chaque inspection.

Traductions. En allemand et en portugais, dix-neuf textes restaient en anglais (le diagnostic, le radar, la sélection vide du journal) ; ils sont traduits. Les traductions que plus rien n’utilisait sont retirées.

Version 0.63.0

Alertes refaites. Chaque alerte tient dans une bannière illustrée, plus large. Le cadre dit d’un coup d’œil ce que le joueur est pour vous : ami, méfiance, ennemi, inconnu, ou un message de la guilde. Le signe de la relation est celui des barres de nom (cœur vert, œil orange, cœur brisé rouge), un petit écusson donne sa faction, un sceau l’événement (prime, revanche, compte réglé, bon groupe, appel à l’aide), une bourse ou un parchemin la prime, un bandeau doré le montant. Le Tueur de guilde prend le cadre ennemi, même si vous ne le connaissez pas. Votre note sur le joueur reste affichée sous son nom, à côté de vos morts face à lui. Un clic sur la bannière sélectionne le joueur dans le monde (hors combat). Le bouton Fiche ouvre son dossier, un second bouton fait l’action de l’alerte (Contrat, Rechercher, Ajouter en ami, À recevoir, À régler), la croix ferme. Les alertes d’or montrent leur emblème et la somme.

L’avis de la guilde sur les autres guildes. La page Guildes du livre Guilde dit, pour chaque guilde croisée, ce que la guilde en pense : en guerre, hostile, mal vue, partagée, sans histoire, bien vue ou alliée. Personne ne le décrète : il est calculé depuis les carnets de tous les membres (les combats des trente derniers jours, les amis et rancunes posés à la main, l’avis que chacun déclare), une voix par joueur. Chaque état a sa raison écrite. Un clic ouvre la fiche de la guilde : ses combats contre la guilde, ses chasseurs, et votre propre avis, qui compte pour une voix. Le partage suit vos réglages de partage des combats et des liens.

Le tableau des primes. Les primes à chasser sont des affiches clouées sur un tableau de bois : la plus forte en grand à gauche, deux autres à droite. Un clic sur l’affiche ouvre le contrat, un clic sur le portrait la fiche du joueur. L’historique devient un registre d’archives : onglets Terminées, Expirées et Annulées, un tampon par contrat, le règlement sur sa ligne, les comptes à gauche. Une nouvelle prime se pose en six étapes, avec l’aperçu de l’affiche en direct. Le choix de la cible trie par morts subies et grise les joueurs qui ont déjà une prime.

Plus aucun mot coupé. Les boutons et les textes d’une ligne rétrécissent pour tenir, dans toutes les langues et en gros caractères.

Journal de guilde. Une mort dont le coup fatal est inconnu y figure aussi, au nom du joueur qui vous a fait le plus de dégâts.

Redémarrez le jeu après l’installation (nouveaux fichiers).

Version 0.62.1

Membres actifs. Une nouvelle page du livre Guilde liste les membres qui utilisent l'addon : leur version (à jour ou ancienne), s'ils sont en ligne ou depuis quand on les a entendus, s'ils partagent leurs combats, et quels personnages appartiennent au même joueur. Les membres absents restent listés soixante jours. Les membres d’avant cette version sont retrouvés grâce à ce que leur addon a déjà partagé (combats, primes, fiches), et la liste se trie par dernière activité.

Un menu plus court. Relations n’a plus que quatre entrées : Bilan, Rivalités, Carte et Registre. Le Registre réunit les anciens Tableaux détaillés, Dettes et Classements ; ses cinq sections s’affichent sous lui : Adversaires (avec la répartition par race, classe, zone et initiative), Dettes, Menaces, Amis et Guildes. La liste des morts et victoires par adversaire, qui existait deux fois, n’est plus que dans Adversaires.
Rivalités, nouvelle page. Cinq bandes de parchemin par page, classées par ce qui ressort entre vous : un tournant récent, un duel disputé, des rencontres répétées, une revanche, ou simplement le bilan. Un clic déplie la bande : vous face à votre rival, le bilan, une phrase qui raconte le dernier tournant, la dette, et vos cinq derniers combats du plus ancien au plus récent, avec sa fiche et la prime. Le récit ne dit que ce que le journal prouve : avec un historique incomplet, il s’en tient au bilan. Une recherche retrouve un rival par son nom ou sa guilde, sans souci des accents. Chaque bande dit pourquoi ce rival compte, d’une phrase qui pique : il vous a pris en traître pendant que vous vous battiez contre des monstres, achevé à 20 % de vie, tué trois fois en vingt minutes, attaqué avec huit niveaux de plus, ou vous l’avez vengé en quatre minutes. La phrase dit quand et où (« Hier soir à Azshara »), jusqu’à deux détails du combat, puis ce que la rivalité a d’habituel : la troisième fois au même endroit, une série, votre dixième combat. Elle se termine par un appel, du plus pressant quand il vous écrase au plus moqueur quand vous le dominez. Ces phrases existent dans toutes les langues de l’addon : français, anglais, espagnol, allemand et portugais du Brésil. Le journal garde désormais aussi la durée du combat, si vous étiez sur votre monture, la taille de votre groupe, le temps écoulé depuis votre dernière résurrection et la vie qui restait à votre adversaire. Le face-à-face oppose votre bleu au rouge de votre rival, avec la date et l’heure de chaque combat.

La page Carte s’habille. Un cadre de laiton entoure la carte, chaque entrée de Relations a son icône, le lieu et ses chiffres passent sous le titre, et une légende dans la colonne de gauche montre les marques de la carte. La couleur d’une zone suit le rapport entre vos victoires et vos morts : aucune à égalité, un vert franc à quatre victoires par mort, un rouge profond à quatre morts par victoire. Sur chaque zone, une petite fraction montre vos victoires en vert au-dessus de vos morts en rouge.
La carte des combats compte ce qu’elle montre. Une mort face à trois attaquants compte pour une, et non trois. Chaque combat est rangé dans la zone de la carte où il a eu lieu, même quand le nom de la zone diffère. Les coups de main ne s’y affichent plus, puisqu’ils ne comptent ni comme mort ni comme victoire. Chaque zone montre ses quarante derniers combats, au lieu de quatre-vingts pour le monde entier. Décocher puis recocher « Vision de guilde » ne fait plus disparaître les combats de la guilde. Un membre qui quitte la guilde disparaît de sa carte et de l’alerte Tueur de guilde ; il revient s’il rejoint la guilde. Surtout, les combats des membres connectés arrivent enfin : la carte de guilde restait presque vide quand vos collègues étaient en ligne. Une zone qui compte des combats sans les montrer le dit dans son info-bulle : ce sont des combats d’avant la carte, ou dont le jeu cachait l’endroit.

Sauvegarde abîmée. Une partie de guilde de la sauvegarde qui revient abîmée (ancienne version, fichier coupé) ne bloque plus l’addon à chaque connexion : ce qui n’a plus la bonne forme est mis de côté et le reste fonctionne.

Sécurité de guilde, sans gêner le jeu. Un membre malveillant ne peut plus remplir votre sauvegarde avec des messages transmis au nom d'autres membres : ils ont leur propre limite. Une prime à laquelle d'autres membres ont mis de l'or garde sa cible face à une prime antidatée. Une fiche de guilde qui donne un faux nom à un joueur que vous connaissez est refusée, et la fiche la plus soutenue passe avant la plus ancienne. Un retrait de fiche n'est redit qu'une fois toutes les cinq minutes par membre. L'historique des primes est borné, sans jamais perdre une prime encore à payer ou à recevoir. Le signalement de messages incohérents ne vise plus que les vrais messages envoyés au nom d'un autre, et un membre qui se connecte juste après un autre reçoit bien vos primes.

Le Journal s’embellit. Le solde d’un adversaire s’allume : un halo doux qui respire, et de petites étincelles qui naissent du chiffre et s’envolent, rubis quand le solde est contre vous, or quand il est pour vous. À côté de votre histoire avec un joueur, une gravure de la région de votre dernier combat ou de votre dernière rencontre : 55 régions, capitales et champs de bataille, de Tanaris au mont Rochenoire.

Cibler depuis l’alerte. Hors combat, un clic sur l’alerte d’un joueur proche le sélectionne, et une cible rouge apparaît au-dessus de son nom (vous seul la voyez). Maj-clic ouvre sa fiche, clic droit ferme l’alerte. En combat, le jeu interdit à un addon de cibler : l’alerte ouvre alors la fiche, comme avant.

Toutes les pages au même style. Les Tableaux détaillés deviennent une page de Relations, avec des filtres en haut, une seule liste et les chiffres de la sélection dans la colonne de gauche. Les Réglages, le Guide et les petites fenêtres prennent les boutons et les cadres du Journal. Un seul cadre de portrait partout, avec le fond de votre faction.

Plusieurs personnages sur un même compte. Un personnage n’annonce plus à la guilde les combats d’un autre personnage du compte (un second personnage pouvait apparaître « tué » dans une zone où il n’était jamais allé ; il se répare à sa prochaine connexion). L’avis de votre compte sur un joueur ne compte plus une fois par personnage dans la guilde. Une étiquette retirée depuis n’importe lequel de vos personnages retire le vote du compte.

Règles plus justes. Une mort va au joueur qui a porté le coup fatal ; les autres attaquants gardent leur agression. La victoire d’un membre du groupe ne compte que si vous étiez en combat avec ce joueur. Une note ou un avis ne compte plus comme une rencontre. Un allié sous contrôle mental n’est plus enregistré comme un tueur, et les dégâts d’une aura (Épines, Aura de vindicte) ne font pas de votre victime un agresseur. Un courrier de paiement revenu sans avoir été ouvert rend la somme due à nouveau. L’export des morts pour une IA compte une mort par combat.

Protections de guilde. Une victoire relayée par un autre membre ne peut plus désigner le gagnant d’une prime. Un membre connecté parle pour lui-même : un message à son nom transmis par quelqu’un d’autre est refusé. Les messages transmis au nom d’un membre ne peuvent plus le faire taire. Les fiches de guilde, les votes et les retraits d’un même membre sont bornés. Quand plusieurs membres se connectent, vous ne renvoyez vos primes qu’une fois toutes les trente secondes. Si un membre envoie plusieurs messages incohérents, la discussion vous le dit une fois.

Redémarrez le jeu après l’installation (nouveaux fichiers).

Quand vous menez contre un adversaire, le solde s’affiche en doré, entouré de petites étoiles qui scintillent.

Solde automatique : quand vous avez l’avantage sur un adversaire (par exemple deux victoires pour une mort), la fiche affiche « +3 » et le dit en clair, au lieu d’un « 0 » trompeur. Il reste votre ennemi : une victoire ne crée pas d’amitié.

Qui utilise l’addon dans la guilde : l’onglet Guilde affiche « Joueurs avec l’addon », en comptant les joueurs et non les personnages (trois personnages du même joueur comptent pour un), grâce à une marque anonyme qui ne nomme personne. Rapport pour les tickets : /gl rapport (ou /gl debug) ouvre un rapport anonyme à copier, avec la langue, le nombre de fiches et de primes, les joueurs de la guilde équipés et les dernières erreurs, gardées d’une session à l’autre. Aucun nom n’y figure. Rien n’est envoyé nulle part : c’est vous qui copiez le texte.

Consolidation. À la connexion d’un membre, vos fiches de guilde, vos avis et vos propres primes repartent en un seul lot, après les messages urgents : une victoire ou un paiement ne reste plus bloqué derrière eux. Deux bannières qui arrivent en même temps s’affichent l’une après l’autre au lieu de s’écraser. Un relais ne peut plus gonfler les totaux de combats d’un membre. Allemand : « von Unbekannt ».

Deux nouvelles langues : allemand et portugais du Brésil. Toute l’interface, les titres et les surnoms. Chaque langue a son fichier, qui ne se charge que pour les joueurs de cette langue ; une phrase absente s’affiche en anglais. Les autres langues du jeu (italien, russe, coréen, chinois) restent en anglais. Redémarrez le jeu après l’installation (nouveaux fichiers).

Le grand catalogue des titres. Le Bilan connaît 16 façons de combattre au lieu de 6 : la victime des plus hauts niveaux, des meutes, des embuscades, d’un seul bourreau ou d’une zone maudite ; le chasseur de plus petits, le tueur de géants, le loup de meute ; le sauveur aux coups de main ; l’oiseau de nuit. Vingt noms par façon, cinq phrases, des noms à vous avec votre némésis ou votre zone, trente titres de zone. Les surnoms des joueurs passent à 18 catégories : le grand qui tape les petits, le rôdeur de nuit, le géant tombé, le petit que vous battez, le croisé sans combat, et six pour les alliés (compagnon, partenaire de duel, frère de donjon, ami, vieille connaissance, habitué), quatorze noms chacune. Plus de 700 noms en tout.

Titres et surnoms. Le Bilan tire votre archétype d’une grande réserve : une douzaine de noms par façon de combattre, et des noms à vous quand les faits le permettent (« Le Jouet d’Arthas », « Le Fantôme de Tanaris », « Le Rival de Noni »). Deux amis qui combattent de la même façon lisent rarement le même nom, et il change chaque semaine. La phrase et le titre de zone varient aussi (« La Terreur de Feralas », « Le Shérif des Paluns »). Les surnoms des joueurs gagnent trois catégories (le campeur, votre cauchemar, le rival) et six noms au moins par catégorie ; un joueur garde toujours le même. Les articles sont justes : « d’Orgrimmar », « des Paluns », « du Bois de la Pénombre ».

Traductions relues en entier. Anglais : « Profile » partout pour la fiche, « Presence » au lieu d’un doublon, « revenge wins », « Testimony », rappels de paiement plus clairs. Espagnol : « Se busca » pour l’avis de recherche, « golpe de gracia », « ganancia » pour l’honneur (plus confondu avec une prime), tournures valables en Espagne comme au Mexique.

Le renvoi de vos propres messages pendant le rattrapage ne s’empile plus quand plusieurs membres arrivent à la suite. Un courrier déjà envoyé à quelqu’un qui a quitté la guilde reste affiché « en transit ».

Dernières retouches du rattrapage de guilde : le membre qui connaît le plus de primes répond le premier, ses propres messages repartent si un second membre arrive pendant l’envoi, et la carte de guilde garde sa place. La fenêtre Primes garde ce qu’un ancien membre a déjà reçu.

Dernière relecture avant la diffusion. À la connexion d’un membre, les gagnants, reçus et retraits du membre qui répond partent toujours en premier. La fenêtre Primes ne compte plus la part de quelqu’un qui a quitté la guilde. Après un plantage du jeu, ce que vous aviez fait pendant la session peut manquer à votre carnet : vérifiez vos courriers envoyés avant de régler une prime une seconde fois.

Dernières corrections avant la diffusion. Les règles fondées sur l’heure des messages sont retirées : elles bloquaient des victoires honnêtes faites pendant l’absence du publieur. Le publieur valide une victoire dès qu’elle lui parvient, comme avant. À la connexion d’un membre, c’est le membre qui connaît le plus de primes qui lui répond. Une part due à quelqu’un qui a quitté la guilde ne bloque plus la prime et n’est plus proposée à la boîte aux lettres.

Corrections de la relecture de la 0.58.6. Un message à votre nom que votre carnet ne connaît pas (plantage, même personnage sur un autre ordinateur) est ignoré, jamais annulé pour la guilde. Une réclamation avec un ami hors guilde dans le groupe compte ; seule sa part n’est pas demandée. Le rappel de paiement attend la liste de guilde.

Corrections avant la diffusion, après trois relectures. Le rappel de connexion ne plante plus quand vous devez plusieurs primes, ne se répète plus à chaque /reload et ne s’emballe plus pendant le rattrapage de la guilde. À la connexion d’un membre, un seul membre lui envoie les primes de la guilde (avant, tous le faisaient). La séparation du carnet par faction garde l’avis de chaque faction. Pluriels corrigés dans le Bilan et les Relations.

Contrôles contre les faux messages. Un membre ne peut plus relayer une contribution, une victoire ou un paiement au nom de quelqu’un qui n’est pas dans la guilde. Si un membre fait passer en votre nom un message que vous n’avez jamais envoyé, il est ignoré et la discussion vous dit qui l’a fait. Deux victoires d’un même chasseur sur une prime doivent être espacées d’au moins une minute. Un membre ne peut pas remplir votre carnet : 600 messages au plus sur 38 jours, et les totaux de combats de la guilde sont bornés. La liste de ce qui peut être relayé n’est plus modifiable par un autre addon.

Rappels de paiement. L’onglet Primes compte les primes que vous devez encore payer (« Primes · 2 »), et l’infobulle du livre de la mini-carte le rappelle en rouge. À la connexion, une bannière « Prime à régler » ouvre directement l’or à envoyer. Un paiement envoyé pendant votre absence est annoncé à la connexion suivante, avec une bannière : le courrier vous attend à la boîte aux lettres.

Corrections après trois relectures indépendantes. Une dette se rembourse aussi quand vous avez donné votre avis à la main, et sans plafond. Un membre ne peut plus, en relayant un message, engager l’or d’un autre (contribution, gagnant, paiement, retrait). À la connexion, un seul membre transmet les primes de la guilde. La vision de guilde n’accepte que les combats de vrais membres. Le partage d’une prime simple ne compte que les chasseurs de la guilde, qui peuvent tous être payés. La séparation du carnet par faction garde tous les compteurs et range aussi les faits anciens. Vos gagnants, reçus et retraits sont renvoyés par vous seul à la connexion d’un membre. Les alertes de paiement ne se trompent plus quand la guilde n’est pas encore chargée, et un contrat remplacé n’est plus annoncé comme payé. Les pages de guilde ne se redessinent plus à chaque combat reçu pendant une synchronisation. Sur la carte, la molette attend que vous lâchiez le bouton. Le Bilan n’affirme plus que vous frappez le premier quand ce n’est pas connu.

Règlement des primes. Quand une prime est remportée, celui qui doit payer reçoit une alerte « Prime à régler » (avec le montant, le nom du chasseur et un son de pièces), et le chasseur une alerte « Prime remportée ». À chaque connexion, la discussion rappelle ce que vous devez et ce qui vous est dû. Un paiement reçu est annoncé. Un règlement non confirmé (un /reload pendant l’envoi) se règle avec deux boutons sur la boîte aux lettres, sans commande à taper. La boîte aux lettres reconnaît les paiements même quand le jeu ne donne pas le nom du royaume.

Corrections avant la diffusion. Deux membres qui se connectent à moins d’une minute d’écart connaissent bien les versions de chacun (plus de faux avertissement). Un contrat qui change pendant que vous le lisez ramène à la liste avec un message, au lieu d’afficher une autre prime. Un royaume illisible garde l’espace de guilde déjà connu. La page Primes ne relit plus tout l’historique à chaque lettre tapée. La séparation du carnet par faction attend que le jeu donne l’identifiant de votre personnage.

Guilde : à la connexion d’un membre, un seul autre membre lui transmet les combats de la guilde (les siens compris), au lieu de tous les membres à la fois. Chaque membre annonce sa version de Grudge Ledger : la page Guilde affiche « Versions à jour », et la discussion prévient une fois quand un membre a une version ancienne ou quand la vôtre l’est.

Alertes : croiser un joueur mis à prix donne une alerte dorée avec un son de pièces, qui dit la récompense (ou « avis de recherche, sans or ») et qui l’a demandée. L’alerte « Tueur de guilde » est orange et porte un bouton « Rechercher » : un avis de recherche gratuit en un clic. Le portrait d’un contrat de prime garde son cadre, son niveau et sa classe devant la tête.

Page Primes refaite au format de Relations et de Guilde. À gauche : À chasser, Historique, Nouvelle prime et les chiffres clés (primes ouvertes, or en jeu, à recevoir, à envoyer). Sur la page : les primes en lignes (cible, montant ou « Avis », victoires, chasse, échéance), avec la recherche, le bouton de liste et « Filtres » du Journal (type, chasse, mon rôle). Un clic ouvre le contrat : les règles en quatre lignes, une seule barre d’actions, les actions du commanditaire à part. La création commence par un choix : « Avis de recherche · gratuit » ou « Prime en or » ; seuls les champs utiles s’affichent.

Nouvel onglet Guilde, à la place de Bilan : le Journal de guilde, les Ennemis de la guilde (les joueurs qui tuent vos compagnons, les plus meurtriers d’abord, avec « Rechercher ») et les Guildes, avec la case « Vision de guilde » et les chiffres clés de la semaine. Le Bilan devient la première page de Relations, à la place de la Vue d’ensemble, et passe à neuf cartes : qui vous êtes, vos chiffres, vos trois personnes (némésis, compagnon, proie), votre territoire, les classes et les races qui vous tuent, qui frappe le premier, votre honneur, votre guilde. La période, les personnages, la copie et les tableaux détaillés sont en haut de la page.

Un carnet par faction. Sur un royaume JcJ, rien ne change : un compte n’y joue qu’une faction. Sur un royaume JcE, vos personnages Horde et vos personnages Alliance ont chacun leur carnet : changer de faction, c’est changer de tout. Un ancien carnet tenu par des personnages des deux factions est séparé une fois, chaque souvenir allant au carnet du personnage qui l’a vécu ; rien n’est effacé. Dans une même faction, vos personnages partagent le même carnet : un joueur qui a tué l’un d’eux est connu des autres. Un avis sur une guilde ne fait plus jamais de vos propres compagnons de guilde des ennemis. Le message sur le partage s’affiche une fois par guilde.

Nouveau Bilan : votre carte de joueur en cinq pages qu’on tourne avec les flèches. Qui vous êtes (votre style de combat et votre titre), vos chiffres, vos deux personnes (votre némésis et votre proie favorite), votre territoire (là où vous mourez et là où vous gagnez), votre guilde (votre part de ses victoires et son pire ennemi). Une seule chose à choisir : la période. « Copier le bilan » donne le texte à coller dans la discussion. Les anciens tableaux restent derrière « Tableaux détaillés ».

Journal de guilde : les filtres fonctionnent maintenant comme ceux du Journal. Une recherche (un membre ou un ennemi), un bouton qui fait défiler les listes (Tous, Morts, Victoires, Mes combats) avec leur nombre, et « Filtres » qui ouvre le même panneau que dans le Journal (période, membre, ennemi, Effacer, Fermer). Relations : les chiffres sous les onglets deviennent des « Chiffres clés » comme sur la fiche d’un joueur, et chacun ouvre sa page.

Journal de guilde : quatre filtres au-dessus des lignes. Le journal d’un seul membre, les combats contre un seul joueur, les morts ou les victoires seulement, et la période (24 h, 7 jours, 30 jours). Carte : les zones où vous mourez sont nettement plus rouges, et le chiffre n’a plus de plaque : rouge pour vos morts, vert pour vos victoires.

Le partage avec la guilde est activé d’office : victoires et morts (avec l’endroit et l’adversaire), repérages, avis. Plus besoin de cocher quoi que ce soit pour que l’addon fonctionne en guilde. Un message unique le dit dans la discussion à la première connexion. Chaque partage se coupe dans les options (pages Relations et Alertes) et par la case « Vision de guilde » de la carte. Vos notes ne sont jamais partagées. Nouvelle page « Journal de guilde » dans Relations : qui a tué qui, où et quand, avec un clic vers la fiche de l’adversaire et un bouton « Rechercher » : un avis de recherche sans or, que toute la guilde voit dans Primes et qui l’alerte quand elle croise ce joueur. Dans la création d’une prime, une récompense laissée vide donne aussi un avis de recherche.

Vision de guilde complétée. Chaque combat partagé dit aussi contre qui. Nouvelle alerte « Tueur de guilde », avec son propre son : elle s’affiche quand vous croisez un joueur qui a tué un membre de votre guilde, même s’il n’est pas dans votre journal, et dit qui il a tué et quand. Un nouveau membre qui coche la case reçoit ce que la guilde sait : chaque membre renvoie ses combats, et l’un d’eux transmet ceux des absents.

Carte des combats (l’onglet s’appelait Terres). Nouvelle case « Vision de guilde » sur la carte : cochée, vous voyez les victoires et les morts des membres qui l’ont cochée, et ils voient les vôtres (la zone et l’endroit, un petit message par combat). Décochée, rien n’est envoyé ni gardé. Les zones meurtrières ressortent enfin : la carte s’assombrit sous elles et chaque chiffre est posé sur une plaque rouge ou verte. Les petits carrés marrons ont disparu : seules les morts et les victoires sont dessinées.

Carte des terres dangereuses refaite sur une seule toile : la molette va du monde entier jusqu’à une zone sans jamais changer de carte. L’image des continents arrive en zoomant, puis le détail des zones que vous avez explorées, toujours au même endroit. Les régions ne sont plus des carrés noirs : la forme de la zone s’allume en rouge selon votre part de morts. Une flèche montre où vous êtes et vers où vous regardez. Deux boutons : Monde et Ma position. Un clic sur le chiffre d’une zone y glisse.

Primes : quand une prime est refusée faute de guilde lisible, le message dit maintenant ce qui manque. Sans guilde, il le dit clairement (une prime se dépose dans une guilde). Si le nom de la guilde n’est pas encore arrivé, l’addon le redemande au jeu. Si le nom du royaume est illisible, le numéro de royaume de votre propre identifiant sert à sa place.

Primes : quand la création est refusée, le message dit maintenant pourquoi (joueur sans identifiant dans votre livre, guilde ou royaume illisible, prime sur soi-même) au lieu de « Vérifiez le contrat ». Le nom du royaume est aussi lu d’une seconde façon quand le jeu ne donne pas la première, ce qui pouvait bloquer toutes les primes.

La carte des terres dangereuses se parcourt librement : la molette zoome sur le pointeur, un clic maintenu déplace la carte. Les zones où vous avez combattu sont teintées dans leur vraie forme, d’autant plus rouges que vous y mourez par rapport à votre pire zone (verte si vous n’y avez que gagné). En zoomant, les teintes s’effacent et chaque combat apparaît à son endroit : un crâne pour une mort, une épée pour une victoire. Au zoom le plus fort, la molette entre dans la zone et son image détaillée ; en reculant, on revient au continent puis au monde, où toutes les zones restent visibles.

La carte des terres dangereuses, dans la page Terres de Relations (jamais sur la carte du monde du jeu). Elle s’ouvre sur le continent où vous êtes : chaque zone où vous avez combattu porte une pastille, plus grande et plus rouge quand vous y mourez souvent. La molette ou un clic sur une pastille entre dans la zone ; la molette dans l’autre sens remonte au continent puis au monde. Dans une zone, chaque combat enregistré depuis la 0.45.0 est un point (rouge : une mort, vert : une victoire) ; le survol dit qui et quand, le clic ouvre le combat. « Voir la liste » rend l’ancienne liste.

Préparation de la carte des terres dangereuses. Chaque combat enregistré garde maintenant l’endroit où il a eu lieu sur la carte (dans votre journal seulement : la guilde ne reçoit jamais la position). Nouvelle commande /gl carte : elle écrit ce que le jeu laisse faire avec les cartes et dessine la zone où vous êtes dans une petite fenêtre, avec un point rouge sur vous.

Les classements rejoignent le livre Relations, au même format : quatre onglets (Menaces, Amis, Combats, Guildes), les listes de l’onglet en boutons au-dessus du tableau, six lignes par page avec portrait, surnom et valeur. Un clic sur un joueur ouvre sa fiche, un clic sur une guilde ouvre ses règles. Les blasons de la page Guildes mènent à l’onglet Guildes des classements.

Relations au format de la fiche : la colonne de gauche ne prend plus qu’un cinquième de la fenêtre et porte les six entrées (Vue d’ensemble, Dettes, Rivalités, Guildes, Terres, Classements) avec trois chiffres : ce qui reste dû, le nombre de dettes et de rivalités. Les pages occupent toute la feuille. Les anciens classements s’ouvrent par « Classements » et gardent pour l’instant leur ancienne présentation.

Une vie pour une vie. Une agression coûte maintenant 2, une mort 5, et une victoire rapporte 5 (elle ne valait que 1). Un joueur qui vous attaque et vous tue vous doit 7 : une revanche venge la mort, une seconde raye la dette. Avant, il en fallait dix. Les trois valeurs se règlent dans Réglages → Relations et JcJ. Si vous n’aviez pas touché aux curseurs, vos soldes sont recalculés avec la nouvelle règle ; si vous les aviez réglés, vos choix sont gardés et seule la victoire passe à 5.

Premiers retours en jeu sur Relations. Les titres suivent le temps : un fait pèse moitié moins toutes les deux semaines. Votre némésis doit vous avoir tué au moins trois fois, récemment ; votre compagnon est un ami avec qui vous groupez, ou un joueur groupé trois fois cette semaine (plus un inconnu croisé il y a longtemps). Les blasons de guilde portent les initiales de la guilde. Correction : dans les classements de guildes, « Mes règles de guilde » chevauchait « Comment lire ce classement ».

Relations, suite : trois nouvelles pages. « Rivalités » montre vos adversaires les plus tenaces un par un, avec le score, ce qu’il vous doit et le fil daté de vos combats. « Guildes » affiche en blasons celles qui pèsent dans votre livre (« En guerre » si vous avez posé cette règle, sinon « Hostile » ou « Amie » selon les faits). « Terres » liste où vous mourez, zone par zone, et à cause de qui. La colonne de gauche a six entrées ; « Classements » ouvre les quatorze classements d’avant, avec un bouton de retour.

Relations raconte une histoire. La page s’ouvre sur « Votre monde » : votre compagnon, votre némésis et votre proie favorite en grand, ce qui s’est passé cette semaine et les dettes à régler en premier. Nouvelle page « Dettes » : le registre de ce qu’on vous doit, la plus lourde en tête, et les dettes réglées rayées à la plume. Les joueurs gagnent un surnom tiré des faits (« Le Fléau de Tanaris », « Frappe dans le dos », « Chasse en meute », « Votre proie favorite », « Fidèle compagnon »). Les classements d’avant restent accessibles par Menaces, Amis, Combats et Guildes. Un fichier est ajouté : relancez le jeu une fois, un /reload ne suffit pas.

Journal, barre du haut épurée : la rangée de quatre boutons (Tous, À régler, Amis, Signalés) devient un seul bouton qui nomme la liste affichée avec son nombre, par exemple « À régler · 29 ». Un clic passe à la liste suivante. « Filtres » est à côté et réunit tout le reste, y compris l’ordre de tri. Anglais et espagnol : un seul mot par idée (« opinion » et « balance », « opinión » et « saldo »).

Corrections après relecture du code : un coup de main ne peut plus s’ajouter à une vraie victoire pour la même mort (la victoire le remplace), il n’est plus compté comme une agression ni affiché deux fois dans l’histoire, et il reste rattaché au combat où vous êtes mort. Les modèles 3D gardés ne se remplacent plus sans cesse dans une mêlée de plus de douze joueurs. Deux textes corrigés dans les classements.

Le signalement de bug ajouté en 0.37.0 est retiré : il demandait trop d’étapes pour être utilisé. Le rapport anonyme de /gl debug reste disponible.

Nettoyage : les pages Face-à-face et Armurerie du Journal, que plus personne ne pouvait ouvrir depuis la 0.33.0, sont retirées du code. Rien ne change à l’écran : la fiche du joueur les remplace, et le filtre « Mes face-à-face » de l’histoire détaillée reste.

Coup de main : si vous combattiez un joueur et que le jeu vous donne de l’honneur pour sa mort, alors qu’un inconnu hors de votre groupe porte le coup fatal, le Journal l’inscrit comme un « coup de main ». Ce n’est pas une victoire : il a son propre compteur sur la fiche, n’entre pas dans le solde et ne règle aucune dette. Une victoire de groupe reste une victoire.

Modèle gardé : dès qu’un adversaire est repéré (cible, survol, barre de nom), l’addon garde son modèle 3D réel, avec son équipement. L’onglet Équipement de sa fiche l’affiche quand il n’est plus en vue (« Vu en jeu à 21:40 »). Douze joueurs au plus, jusqu’au prochain rechargement : rien n’est enregistré sur le disque. Fonctionne avec l’addon seul.

Mesuré en jeu avec /gl sonde : Forever laisse inspecter un joueur de votre faction (réponse en 0,2 s) et jamais un joueur ennemi. La fiche ne promet plus une lecture impossible et l’addon n’envoie plus de demandes inutiles. Programme de synchronisation Armurerie (facultatif, hors jeu) : le fichier lu par le jeu est reconstruit après chaque joueur et non en fin de tournée ; un /reload interrompt la tournée pour servir d’abord les nouveaux joueurs.

Avec l’addon seul, sans Armurerie ni studio : la fiche de celui qui vient de vous tuer n’est plus vide. Sa classe, sa race et sa faction s’affichent tout de suite, même s’il n’a jamais été ciblé. L’aperçu dit « Comment il vous a tué » : ses sorts les plus lourds, le total des dégâts, la durée et le coup fatal, tirés du journal de combat. La colonne de gauche ne montre plus de tirets : elle liste ce qui a été lu, ou dit comment la lecture se fait. Lecture en jeu : une valeur cachée par le jeu en combat est relue deux secondes plus tard (et non une minute) ; l’inspection part dès que le jeu l’autorise ou que le joueur est proche (les deux n’étaient pas nécessaires). Nouvelle commande /gl sonde : ciblez un joueur, elle écrit dans la discussion ce que le jeu laisse lire sur lui, puis ce que l’addon a réussi sur vos derniers adversaires.

Lecture de l’adversaire pendant tout le combat : après une agression, une mort ou une victoire, l’addon réessaie une fois par seconde pendant trois minutes. Dès que l’adversaire a une barre de nom, qu’il est ciblé ou survolé, sa vie et ses statistiques sont lues ; son équipement et ses talents sont inspectés dès qu’il passe à portée (environ 30 m). Croiser un ennemi connu rafraîchit aussi sa fiche. L’Armurerie, elle, ne peut se charger qu’après un /reload : un addon ne peut pas lire Internet pendant le jeu.

Journal allégé : quatre vues rapides avec leur compteur (Tous, À régler, Amis, Signalés) remplacent les neuf boutons de filtre. Le bouton « Filtres » ouvre un panneau qui réunit tous les autres (avis, faction, étiquettes, notes, détail des lignes) et indique combien sont actifs. La liste montre sept joueurs au lieu de six (onze en mode compact) et chaque ligne dit quand et où le joueur a été vu. À droite, plus de barre d’onglets : le résumé raconte « Votre histoire » avec le joueur, la guilde est étiquetée et « Ouvrir la fiche » mène à la fiche complète (combats, équipement, talents). « Histoire détaillée » et « Toutes les notes » s’ouvrent depuis « Autres actions », avec un retour au résumé. Correction : en mode compact, le cadre des portraits ne se dessine plus par-dessus les noms.

Rancune à votre mesure : Réglages → Relations et JcJ, deux curseurs fixent ce que pèsent une agression et une mort, de 0 à 10 (5 et 5 par défaut). Tous les soldes automatiques sont recalculés aussitôt ; notes, compteurs et histoire ne changent pas. Appeler la guilde : le bouton rejoint le bisou et le crachat, au même endroit et dans le même style ; il prévient la guilde du joueur ciblé et de votre zone.

Des histoires, pas seulement des chiffres. Journal : le filtre « Comptes à régler » liste les joueurs qui vous doivent encore quelque chose, la dette la plus lourde en premier ; « Tous les signalés » réunit les joueurs étiquetés ; votre Némésis (celui qui vous a le plus tué) et votre Compagnon (celui avec qui vous avez le plus groupé) portent leur titre. Revanche : une bannière quand vous tuez un joueur qui vous devait quelque chose, puis « Compte réglé » quand la dette tombe à zéro. Appel à l’aide : le bouton « Appeler la guilde » d’une alerte prévient tous les membres, avec le nom et la zone. Côté amis : après quinze minutes de groupe avec un inconnu, l’addon propose de l’ajouter en un clic ; la fiche d’un joueur de votre faction a les boutons Chuchoter et Inviter. Fiche → Relations : « Votre histoire avec lui », un court récit daté, avec un bouton Copier pour le chat ou Discord. Duels : gagnés et perdus sont comptés à part, jamais dans le solde.

Portraits : le cadre doré, l’icône de classe et le médaillon de niveau s’affichent maintenant au-dessus du visage animé, partout (Journal, fiche, primes). Fiche : les avis se lisent en lignes « Vous », « Guilde », « Prime » ; le calcul de votre solde apparaît au survol de votre pastille et dans Combats.

Veille de guilde : quand un membre croise un joueur qu’il tient pour ennemi, une cible de prime ou un joueur mal vu de la guilde, les autres membres reçoivent une alerte « Repéré par la guilde », avec le nom du joueur, le membre qui l’a vu et la zone. Vous êtes alerté si ce joueur compte pour vous (votre ennemi, votre méfiance, une prime ouverte, l’avis de la guilde), ou si l’ennemi d’un collègue se trouve dans votre zone. Rien n’est ajouté à votre journal. Réglages → Alertes → Veille de guilde : « M’alerter des repérages » est coché par défaut ; « Signaler mes repérages » ne l’est pas, car il indique à votre guilde la zone où vous êtes. Au plus un signalement par joueur toutes les deux minutes. Tous les membres doivent avoir cette version.

Correction : la flèche des combats s’affichait comme un rectangle vide (caractère absent de la police) ; elle devient « » ». Le portrait de la fiche est plus grand.

Fiche joueur, troisième version. La colonne de gauche ne prend plus qu’un cinquième de la fenêtre ; la page de droite gagne la place. Sous votre avis, le calcul du solde (« 2 agressions × −5 · 2 morts × −5 »). Sept chiffres clés choisis selon la classe : Esprit pour un prêtre, Force pour un guerrier, Agilité pour un druide farouche. L’Aperçu montre six faits au lieu de quatre, sans phrase d’introduction. Combats se range en quatre sous-onglets : Vous, Guilde, Primes, Armurerie. Talents montre les arbres seuls ; la spécialisation est écrite dans la colonne. Le détail d’un combat se lit en trois sous-onglets : Résumé, Builds, Preuves. Un nouveau fichier d’image : relancer complètement le jeu.

Plus aucune barre de défilement : le détail d’un événement, la synthèse du Journal et le récit du Bilan se lisent en pages, tournées avec les flèches en bas à droite ou la molette, sans couper une ligne. Les zones de saisie (notes, diagnostic) n’ont plus de barre ; la molette et le curseur déplacent le texte. Un long nom de sort (« Mot de l’ombre : Douleur ») rapetisse pour tenir dans sa carte. Le calcul du solde affiche les poids actuels : « 2 agressions × −5 · 2 morts × −5 = −20 ».

Un combat, une seule ligne : une agression et la mort qu’elle cause forment un seul combat dans la fiche (« Agression → Vous a tué · coup fatal »). Des coups à moins de deux minutes d’écart font partie du même combat ; une mort ou une victoire le termine. Une escarmouche sans mort reste une seule ligne. Un même combat ne coûte qu’une agression (−5), même si vous sortez et rentrez en combat. « Combats ces 7 derniers jours » compte des combats, pas des coups.

Victoire de groupe : si un membre de votre groupe porte le coup fatal à un joueur que vous combattiez, c’est votre victoire aussi, même juste après votre mort (« Vaincu avec votre groupe »).

Groupes : un joueur avec qui vous avez groupé sans le connaître, puis que vous ajoutez au carnet dans les six heures (par exemple en le marquant Ami après le donjon), garde ce groupe. Rencontres indique aussi où vous l’avez croisé.

Photos du studio : la pose « menace » d’Avatar Replay Lab s’affiche, dans l’ordre du studio.

Carnet des rancunes : une agression compte dès le premier coup. Celui qui vous attaque prend −5 et devient ennemi tout de suite, même s’il ne vous tue pas. S’il vous tue, c’est −5 de plus (−10 en tout). Si vous le tuez ensuite, il reste ennemi : vos victoires (+1 chacune) font remonter le score, mais un agresseur ne sort jamais du carnet tout seul. Exception : s’il ne faisait que riposter à une attaque que vous avez lancée, l’agression ne compte que −1 et ne le rend pas ennemi. Une mort sans agression vaut −5 : ennemi tant qu’elle n’est pas rachetée, méfiance pendant le rachat. Les anciens scores sont recalculés au chargement, sans rien effacer.

Avis de la guilde : un joueur que vous ne connaissez pas, mais que vos collègues détestent, apparaît comme ennemi (total des témoignages de −10 ou moins) ou en méfiance (total négatif, ou étiquette Butin ninja, Départ anticipé, Toxique, Sabotage ou Boosté sur sa fiche de guilde). Le marqueur et l’alerte sonore se déclenchent, avec « Avis de la guilde » dans l’alerte, sans l’ajouter à votre journal. Votre propre avis passe toujours en premier ; sur la fiche, votre pastille reste la vôtre. Un témoignage retiré cesse de compter.

Nouvelle mise en page de la fiche. Colonne de gauche : votre avis, celui de la guilde, la prime et les étiquettes en pastilles de couleur, neuf chiffres clés, « vu il y a 2 h ». Aperçu sur une seule page : quatre tuiles (vous contre lui avec la barre victoires et morts, la guilde, la dernière rencontre de vous et de la guilde, les primes), quatre faits en grand (« Tous les faits » ouvre la liste datée), la présence sur douze mois et le dernier combat. Nouvel onglet Habitudes : grille jour et heure, zones et évolution en listes qui tournent leurs propres pages. Relations : ce que chacun en pense avec une pastille par membre, chronologie groupée par jour avec l’auteur en étiquette. Pour un joueur de votre faction jamais combattu, Combats devient Rencontres (groupes, échanges, signalements). Un nouveau fichier : relancer complètement le jeu.

Corrections : les migrations du carnet sont numérotées et gardent ce qu’elles remplacent (une ancienne mort « probable » garde sa nature d’origine) ; l’onglet Relations de la fiche ne lit plus tout le journal, seulement le joueur affiché.

Confidentialité : quand rien n’est coché, votre client ne répond plus aux demandes de la guilde qu’avec des relevés publics (Armurerie, inspection) ; rien de votre carnet ne part, ni la date de votre dernière rencontre. Décocher « Partager mes faits datés et mon avis de guilde » retire tous vos témoignages en un seul message, renvoyé à chaque connexion tant que la case reste décochée : quitter le jeu juste après ne laisse plus rien chez les autres. Les fiches de guilde portent un identifiant de compte propre à chaque guilde, qui ne relie plus vos personnages d’une guilde à l’autre ; vos anciens avis gardent l’ancien identifiant.

Fiche sans barre de défilement : la colonne de gauche est fixe, et un onglet trop long se découpe en pages, tournées avec les petites flèches en bas à droite ou la molette. L’export pour une IA devient une ligne « Exporter » sous les combats datés. Habitudes : une vue des douze derniers mois (un carré par jour) et la grille jour × heure, toutes deux à quatre niveaux (1, 2, 3-4, 5 et plus) avec une infobulle sur chaque case. Chaque joueur qui vous frappe pendant votre mort apparaît comme « Vous a tué » ; le coup fatal reste précisé.

Photos du studio : si l’addon séparé Avatar Replay Lab est installé et a photographié le joueur, la fiche affiche son buste dans la colonne de gauche. Dans l’onglet Équipement, quand le joueur n’est pas visible, une pose photo remplace la tenue reconstituée ; un clic montre la pose suivante. Sans Avatar Replay Lab, rien ne change.

Talents : l’onglet commence par la spécialisation du joueur et sa répartition (« Spécialisation : Combat farouche (0/31/20) »), puis ses talents décisifs : ceux d’un seul rang, souvent un sort, et ceux des rangées profondes.

Rapport de mort : le détail d’une mort indique la durée du combat, votre vie au début, le nombre d’adversaires, les dégâts reçus par joueur et par sort, et le coup fatal. Les soins, les contrôles et les auras ne sont pas relevés. Votre propre spécialisation est maintenant gardée dans le build de chaque combat. Bilan → « Exporter mes morts pour une IA » (et Fiche → Combats → « Exporter mes morts contre lui ») prépare un texte sélectionné à copier dans Claude ou ChatGPT : vos dix dernières morts, les builds et les dégâts reçus, sans aucun nom de joueur. Un nouveau fichier : relancer complètement le jeu après la mise à jour.

À savoir : l’Aperçu de la fiche donne des faits datés tirés de votre journal, sans note de menace. Qui ouvre le combat, écart de niveau moyen, ses sorts contre vous, ses complices, séries de victoires ou de morts, combats des 7 derniers jours, heures habituelles et jours où il a été vu. Cliquez sur « Faits » pour voir les événements qui justifient chaque phrase ; un combat ouvre son détail. Habitudes : une grille jour × heure montre quand le joueur est vu, et ses zones les plus fréquentes. Les apparitions sont notées à chaque nouvelle rencontre ; les événements déjà dans le journal comptent aussi. Un nouveau fichier : relancer complètement le jeu après la mise à jour.

Dossier de primes : la fiche dit combien de fois un joueur a été mis à prix dans votre guilde, l’or promis, combien de fois il a été tué, les primes expirées ou retirées et les contrats honorés. L’onglet Combats liste chaque prime (date, montant, chasseur, délai, paiement). Ce résumé est gardé après les 38 jours d’effacement des événements de primes. Relations : une ligne par membre avec son avis et son bilan contre ce joueur, puis le total de la guilde ; les boutons Moi, Guilde et Tout filtrent les interactions datées.

Nouvelle fiche joueur : elle s’ouvre sur l’Aperçu (dernière rencontre, dernier combat, bilan avec la guilde, primes, évolution). La colonne de gauche reste la même sur tous les onglets : niveau, classe et spécialisation, votre avis et celui de la guilde, prime ouverte, six chiffres clés, dernière fois vu et date des relevés. L’onglet Combats réunit votre face-à-face, la liste datée des combats (cliquez pour ouvrir le détail) et le palmarès de l’Armurerie. Toutes les caractéristiques sont dans Équipement → « Voir les caractéristiques ». L’onglet Factions est retiré.

Historique daté : la fiche retient l’évolution de chaque joueur (niveau, niveau d’objet, spécialisation, guilde, pièces d’équipement), avec la date de chaque changement. Elle affiche ce qui a changé, par exemple « Niveau : de 32 à 38 (depuis le 12/11) ». Chaque victoire, mort ou agression garde le build des deux joueurs au moment du combat ; le détail du combat l’affiche en tête. Un nouveau fichier : relancer complètement le jeu après la mise à jour.

Fiche fiable : chaque onglet de la fiche dit qui a relevé ses données et quand (« Inspection de Megumin · 19/11/2026 22:12 », « Votre relevé Armurerie »). Apercevoir soi-même un joueur ne fait plus de vous la source de l’équipement reçu d’un collègue. Une pièce vue avant le dernier relevé est estompée et son infobulle donne sa date. L’inspection d’une cible de prime ou de fiche de guilde, sans fiche personnelle, est gardée après /reload.

Relevés de guilde : un membre qui se connecte reçoit l’équipement, les talents et les statistiques des primes et des fiches de guilde dès sa première demande, au lieu d’attendre plus de 5 minutes. Un seul membre répond, et seulement avec ce qui manque : le canal de guilde ne reste plus saturé. Les primes passent avant les relevés. Tous les membres doivent installer la 0.13.0 pour échanger les relevés ; la 0.12.0 ne les échange pas avec elle. Les primes et les avis restent partagés entre les deux versions.

Primes : « Créée par » identifie le commanditaire. Le nom, le portrait et « Fiche complète » ouvrent le même dossier que le Journal. Les Fiches de guilde proposent aussi cet accès.

Fiche → Relations : retrouvez vos interactions datées, les avis et étiquettes de guilde, les mises à prix et le solde de chaque témoin (par exemple −11 · Ennemi). Chaque récit garde son auteur ; il ne change pas votre propre carnet. Réglages → Relations et JcJ → « Partager mes faits datés et mon avis de guilde » transmet les 32 derniers faits structurés de votre personnage par cible publiée ou primée, avec le solde et la relation. Désactivé par défaut. Vos notes et motifs libres restent privés. Tous les participants doivent installer cette version ; l’auteur doit être connecté pour fournir son témoignage à un nouveau destinataire. Les données reçues sont conservées après /reload. Sans relevé disponible, équipement, talents et statistiques restent inconnus.

Armurerie : les contacts ajoutés par nom complet depuis le chat peuvent recevoir une fiche du compagnon. Le Journal conserve le dernier relevé chargé dès que le contact est connu. L’onglet Équipement affiche le modèle du personnage identifié en jeu tant qu’il est visible. Hors de vue, la fiche reconstitue la tenue avec la race et le sexe observés et les pièces enregistrées. Pendant le chargement, le portrait reste sur le parchemin. La cabine d’essayage applique les objets à un modèle de joueur compatible et vérifie la forme chargée. Le compagnon lit le Journal après /reload ou à la déconnexion. Après l’import, un nouveau /reload charge les données. La première installation du module privé peut nécessiter un redémarrage du jeu.

Journal → Fiches de guilde. Sélectionnez un contact et publiez sa fiche pour ouvrir les avis de guilde. Chaque membre peut donner ou retirer ses étiquettes. La synthèse compte les avis actifs et l’historique indique le personnage et la date. « Masquer pour moi » est personnel. Le compte qui a publié dispose aussi de « Retirer pour la guilde ». Le partage automatique des nouvelles fiches et des prochaines étiquettes se règle par guilde.

Les insignes des étiquettes sont visibles dans la liste du Journal et en haut de la fiche. Le bouclier vert à coche signifie « Fiable ». Survolez les insignes de la fiche pour lire leurs noms.

Journal → Notes → Étiquettes : ajoutez ou retirez vos repères privés (butin ninja, joueur boosté, départ anticipé, comportement toxique, sabotage, fiable). Retrouvez-les à l’invitation, en groupe, au survol et avec le filtre du Journal.

Relations → Guildes regroupe les relations, les combats, les membres connus et les avis de guilde. La commande /gl guildes ouvre cette rubrique.

Alpha : ouvrir /gl, puis Primes. Un clic sur une ligne sélectionne la cible ou le contrat ; le portrait du contrat ouvre la fiche du joueur (équipement, arbres de talents, JcJ et réputations). À la boîte aux lettres, sélectionner la prime ; le jeu prépare une part à la fois. Cliquer manuellement sur Envoyer pour chaque destinataire.

Nouveau : médaillon de niveau sur le coin inférieur gauche du portrait et niveaux côte à côte dans l’histoire. Un portrait visible peut être retenu pendant la session même si le journal est fermé.

Le Bilan affiche les victoires et les morts. Les royaumes Forever sont explicités. Chaque nouveau combat conserve les niveaux disponibles à ce moment-là.

La version 0.10.3 compte chaque adversaire ayant participé à une mort en monde ouvert, même si une créature porte le dernier coup. Les anciens compteurs sont réunis à la mise à jour. La résurrection réactive les alertes. Le journal conserve les portraits récemment vus pendant la session et affiche votre honneur enregistré dans la synthèse. Le gain adverse est inconnu.


Interface en français, anglais ou espagnol selon la langue du jeu. Anglais par défaut pour les autres langues.
The interface follows your WoW text language: English, French or Spanish.
La interfaz utiliza el idioma del juego: español, francés o inglés.
Journal des amis et des rancunes pour WoW Forever (interface 16001).

INSTALLATION
Copier le dossier GrudgeLedger dans Interface/AddOns, puis redémarrer le jeu.
Utiliser Grudge Ledger seul pour cette fonction : désactiver Grudgebook et Worth
Remembering pour éviter plusieurs menus et marqueurs concurrents.
Aucune dépendance à ces deux addons n'est nécessaire.

0.10.2 — Portraits hors de portée

Le portrait en direct a priorité. Le livre affiche ensuite le portrait enregistré
de l’Armurerie si le module local GrudgeLedgerPortraits contient ce personnage.
Les portraits personnels sont séparés du dossier GrudgeLedger à partager.

0.10.1 — Depuis la synthèse, Autres actions > Supprimer la fiche… demande
confirmation pour le joueur nommé. Les bilans sont recalculés après suppression.
Le badge de classe s’affiche au premier plan lorsqu’il chevauche un portrait.

0.10.0 — Initiative et honneur en PvP sauvage

Dans Bilan > Vue d’ensemble > Initiative, « Revanche » compte une victoire
confirmée quand votre personnage engage un adversaire qui l’avait déjà tué.
Si le début du combat manque, la victoire compte avec « Initiative inconnue ».
Cliquez sur « Honneur reçu » pour retrouver les gains annoncés par le jeu dans
la période choisie. La fiche Face-à-face réunit les gains liés à cet adversaire.
L’honneur partagé peut être reçu sans avoir porté le coup fatal.

0.9.2 — Relire et vérifier un combat

Journal > Face-à-face réunit les résultats de ce personnage. « Voir les combats dans l’histoire » ouvre les événements comptés.
Si le jeu attribue le coup fatal à un autre joueur, une victoire déduite du gain
d’honneur pour ce même combat est écartée. Les classements des amis et menaces les plus
recroisés commencent à la deuxième rencontre enregistrée sur le compte.

0.9.1 — Journal et victoires PvP

Le Journal et les Guildes ouvrent une fiche quand la liste contient des résultats.
Un coup fatal attribué à votre personnage ou à son familier peut confirmer une
victoire déjà détectée.

0.8.2 — Police du journal

Au premier chargement de cette version, le journal adopte « Grimoire · PT Serif ».
Vous pouvez ensuite choisir la police du jeu dans Réglages > Apparence > Classique.
Votre choix est mémorisé pour le compte.

0.8.1 — Lecture du journal

En ouvrant le Journal, la personne avec qui vous avez interagi en dernier figure en tête.
Une recherche validée avec Entrée ou la loupe retrouve votre tri préféré. Effacer la recherche
rétablit la chronologie. Dans Réglages > Apparence, choisissez Grimoire pour la nouvelle
typographie. Le titre doré du livre apparaît dans les deux modes de lecture.

0.8.0 — Rencontres et monde ouvert

Journal > Face-à-face présente les résultats confirmés de votre personnage avec ce contact.
Histoire précise les circonstances de combat que le jeu a permis d'observer.
Bilan > Par zone ouvre les sous-zones et propose de mesurer le temps passé en monde ouvert.
Mon année prépare un résumé chiffré à copier. Classements > Amis permet de trier par temps en groupe.
Dans Réglages, activez à votre convenance les signaux indirects (Alertes), l'historique privé
des échanges terminés (Relations et PvP), les badges du chat ou les infobulles compactes (Apparence).

0.7.2 — Portraits et PvP sauvage

Le livre affiche le portrait d’un joueur si le client le rend disponible.
Une fois le joueur hors de vue, sa fiche utilise ses emblèmes connus.
Les dégâts et les morts causés par un familier peuvent être attribués à son
maître lorsque son identité est établie. La fiche précise la preuve.
Dans Bilan, « Par zone » regroupe les victoires et les morts au lieu du combat.
Dans Réglages > Apparence, « Grimoire · PT Serif » utilise des titres gras et des annotations en italique. « Classique » conserve la police du jeu.

0.7.1 — Registre de campagne

Ouvrez le livre avec /gl. L’onglet Journal présente les rencontres et les notes.
Classements, Guildes et Bilan sont accessibles depuis le même bandeau.
La roue dentée ouvre les réglages de lecture, les alertes et le guide.
Les fiches restent dans les SavedVariables de votre compte.
La commande /gl version indique la version chargée par le jeu.
Histoire permet de vérifier un fait PvP. Notes conserve les brouillons pendant
la session. Le Bilan comprend une carte annuelle et un classement des adversaires.

0.6.0 : bilan personnel et chronique

/gl bilan : tableau d'honneur, morts, victoires, agressions, némésis et adversaire
le plus vaincu.
Choisir personnage actuel, compte ou archives sans auteur ; toutes les dates,
sept jours, trente jours ou une année civile. Ce sont les événements observés,
pas une carrière complète. Les anciennes données sans auteur ne sont jamais
attribuées au personnage actuel. Les rencontres non datées restent un souvenir
du compte, pas un chiffre annuel. La carte annuelle est consultable dans l'addon.

/gl chronique : historique global, avec filtres et recherche validée par Entrée
ou OK. Une même mort partagée entre plusieurs agresseurs compte une fois si
l'identifiant de l'événement est disponible. Les événements corrigés et ceux des
champs de bataille sont exclus des totaux. Les archives sans identifiant ne
permettent pas toujours de reconnaître une même mort.

L'index recherche plusieurs mots dans les noms, guildes, notes, zones, races et
classes. Le tri, les filtres et la seconde ligne sont configurables. Les notes
peuvent être modifiées ou supprimées, avec confirmation avant suppression.

Réglages : avertissement de groupe facultatif, désactivé par défaut. Seul un
ancien agresseur avec un événement PvP est annoncé dans un petit groupe, hors
champs de bataille/arènes/raids. Aucun envoi de note personnelle. Limites : une
annonce par minute pour le groupe, trente minutes par personne, et plus de dix
minutes sans présence observée avant une nouvelle annonce. Pas de file d'attente.

Le solde automatique conserve -10 par mort et +1 par victoire : deux morts
demandent vingt victoires, sans annuler d'autres dettes ou les choix personnels.
Les boutons de gestes rapides restent disponibles. Le partage de guilde et les
primes sont réservés à une future version ; le radar druide reste en pause.

Validation hors jeu : 25 scripts de tests et 39 vues contrôlées. Un /reload charge
les changements Lua ; le rendu, les sons et les API restent à vérifier en jeu.

0.5.12 : calculs et affichage plus légers

Les vérifications périodiques partagent brièvement les informations d'identité ;
les actions lisent toujours les informations à nouveau. Les icônes stables ne
sont plus repositionnées et rechargées à chaque passage. Les statistiques de
guilde sont recalculées après un changement utile, pas à chaque rafraîchissement.
Le calcul des gestes amicaux ou hostiles relit seulement les nouveaux événements.
Les historiques et choix personnels sont conservés ; aucune dépendance ajoutée.
Le détecteur druide reste expérimental, manuel et inchangé dans cette version.


0.5.9 : validation complète et notifications de zoom

Une notification de zoom ne suffit plus à interrompre l'essai : le zoom et la
portée réels sont vérifiés à la mise à jour suivante. Un changement indique les
valeurs reçues et attendues ; une portée initiale illisible impose encore l'arrêt
sur notification, avec un motif précis. Le rapport compte ces notifications.
La détection fiable en jeu reste à valider.

Un essai réel 0.5.7 sur le client 70888 a relu deux fois un joueur témoin,
sans survol manuel, avec des contrôles vides réussis : 69 positions, 53 lectures,
12 textes distincts en 2,1 secondes. Ce n'est pas une preuve de douze joueurs
identifiés ni de détection continue fiable. Le radar reste manuel et expérimental.

Après /reload : en félin, Pistage des humanoïdes actif, hors combat et instance,
cibler un joueur humanoïde immobile visible comme point sur la minimap.
Ouvrir /gl debug, cliquer Préparer la minimap, puis Validation druide.
Placer la souris sur le décor vide dans les trois secondes, puis rester immobile.
La minimap disparaît pendant au maximum 12 secondes ; /glradar stop annule.
Le témoin peut être inconnu du livre. /glradar rapport retrouve le résultat anonyme.

/glradar validation tente toute la grille (225 positions) au lieu de s'arrêter
au premier témoin trouvé comme /glradar test. Le rapport compte les positions
lues/ignorées et mesure le travail synchrone cumulé et l'appel le plus coûteux,
si le chronomètre natif est disponible. Le rendu natif entre appels n'est pas
mesuré : il faut aussi comparer FPS et mémoire en jeu sur plusieurs machines.
La grille espacée peut manquer des points ; un résultat vide ne garantit pas la sécurité.

144 cas simulés vérifient protocole, interruptions, restauration et limites :
229 lectures natives maximum, au plus une par image rendue, 12 secondes,
dix rapports sans noms. Aucun balayage ne tourne au repos. Avant toute activation
automatique facultative, il reste à vérifier les identités, les configurations
de minimap et les performances réelles. Voir DEVELOPMENT.txt dans les sources.

Correctif 0.5.7 : boutons de minimap pendant le balayage

Les éléments attachés à la minimap peuvent passer sous la souris immobile pendant
le balayage. Ces points sont désormais ignorés et comptés, sans lire leur
infobulle ni désactiver leurs boutons. Une fenêtre extérieure arrête l'essai ;
un point de contrôle masqué empêche de valider le résultat. 113 cas simulés
vérifient le protocole, dont cet arrêt au deuxième point et la restauration.
Un essai ultérieur a validé un témoin, sans valider un radar continu.
Après /reload : /gl debug, Préparer la minimap, Validation druide avec un joueur ciblé.

Correctif 0.5.6 : arrêts du test druide expliqués

Le témoin peut être un joueur inconnu : aucune entrée dans le livre n'est requise
ni créée par le test. Zéro correspondance connue ne signifie pas zéro lecture.
Le rapport distingue cible absente, PNJ/familier, soi-même et identité illisible
ou incomplète. Une erreur de géométrie précise maintenant la propriété, la valeur
reçue et la valeur attendue. La version de l'addon figure dans chaque rapport.
La comparaison des dimensions tolère les petits arrondis (0,1 unité d'interface),
comme la position. Un changement réel de la minimap arrête toujours l'essai.
Un /reload suffit. 100 cas simulés du détecteur vérifiés ; la disponibilité des
noms sur la minimap du client réel reste à démontrer.

Correctif 0.5.5 : préparation de la minimap depuis le diagnostic

Suppression de l'appel à GetMaskTexture, que la minimap Forever ne fournit pas.
Le masque à restaurer provient des appels natifs SetMaskTexture observés depuis
le chargement de l'addon. Aucun masque par défaut n'est imposé aux autres addons.
Après /reload, ouvrir /gl debug puis cliquer « Préparer la minimap ».
Ce bouton réapplique l'apparence native avec la rotation actuelle, sans modifier
les réglages sauvegardés ni un habillage personnalisé déjà observé. Aucun scan
ne démarre automatiquement ; la préparation est refusée en combat ou pendant un test.
Une fois prête : cibler un joueur immobile visible sur la minimap et cliquer
« Validation druide ». Placer la souris sur une zone vide du monde dans les trois
secondes, puis rester immobile en félin avec le pistage des humanoïdes actif.
Vérifications : 20 suites, dont 90 cas du détecteur. La lecture réelle des joueurs
par le moteur du jeu reste à démontrer ; ceci corrige seulement la préparation.

Nouveautés 0.5.3 : gestes et historique lisible

Les boutons utilisent maintenant la cible sélectionnée, comme /kiss et /spit
sans argument, au lieu de transmettre le nom littéral « target ». Les demandes
refusées par l'API n'ajoutent plus d'avis via les boutons. Les deux factions
passent par les émotes natives ; aucune émote personnalisée n'est substituée.
ATTENTION : cela ne rétablit pas le texte ciblé de /spit, retiré par Blizzard.
Si Forever conserve cette restriction, le destinataire voit un crachat au sol.
L'addon ne peut ni forcer son texte ni confirmer ce que l'autre client reçoit.

L'historique distingue « Vous a tué », « Vous l'avez vaincu » et les participations
possibles. Date, lieu, avis et raisons personnelles restent visibles. Les preuves
techniques restent dans « Corriger le PvP » ; rien n'est supprimé de la sauvegarde.
Les nouveaux événements gardent aussi la sous-zone et la quête explicitement suivie
si elles sont lisibles. Une quête suivie n'est pas une preuve de l'activité réelle.
Les gestes sont des demandes, pas des accusés de réception. Les anciens événements
ne reçoivent aucun contexte inventé. Depuis 0.5.2, un /reload suffit à charger 0.5.3.

Vérifications : 20 suites Lua 5.1 et 27 vues simulées. La réception des émotes entre
factions nécessite encore une vérification par les joueurs sur le client réel.

Nouveauté 0.5.2 : essai du détecteur druide, sans survol manuel de minimap

Il s'agit d'un test de capacité, pas encore d'un radar continu. Rien ne démarre
au chargement, aucun pistage n'est changé et aucune rancune n'est modifiée.
Le précédent test de curseur virtuel a échoué sur le client 70888.
Cette nouvelle méthode déplace temporairement une minimap invisible sous la
souris immobile, via les API Lua du client. Elle ne déplace jamais la souris.

Pour le seul essai nécessitant le vrai client :
1. Redémarrer WoW une fois pour charger le nouveau fichier et son masque.
2. À l'abri, en extérieur, se mettre en félin et activer Pistage des humanoïdes.
3. Cibler un autre joueur immobile, dont le point est visible sur la minimap.
   Un ami convient ; choisir un joueur sous forme humanoïde.
4. Placer la souris sur le décor, hors fenêtres et minimap, puis taper
   /glradar test et rester immobile, sans clic, pendant au maximum 12 secondes.
   Le bouton « Validation druide » dans Diagnostic laisse trois secondes pour replacer
   la souris. La minimap est masquée temporairement pendant le balayage.
5. Copier le résultat avec /glradar rapport, ou via /gl debug.
   /glradar stop interrompt l'essai ; bouger ou entrer en combat l'arrête aussi.

Un résultat positif exige deux lectures du nom témoin, séparées et encadrées
par des contrôles vides. Un nom de propriétaire de familier ne suffit pas.
Un résultat négatif ne prouve pas l'absence d'humanoïdes : mouvement du témoin,
grille de 225 positions et faible fréquence d'images peuvent limiter l'essai.
Les dix derniers résultats gardent le build, l'étape, le motif et les compteurs,
sans noms de joueurs ni infobulles. Les propriétés lisibles sont revérifiées après
restauration ; pour le masque sans getter, seul l'appel du setter est observable,
pas son rendu effectif par le moteur.
Si elle échoue, le test demande /reload et refuse un nouvel essai jusque-là.
Désactiver NodeSight pendant ce test : deux scanners ne doivent pas déplacer
la même minimap. Les autres contrôles de minimap ne sont pas forcés/désactivés.

Il reste à valider la fiabilité dans plusieurs situations avant le radar continu,
ses alertes lointaines et l'option de pistage en félin. Aucun succès simulé ne
déverrouille ces fonctions. Aucune approbation spécifique de Blizzard n'a été
obtenue ; l'accès à une API ou l'existence d'un autre addon n'en constitue pas une.

Nouveauté 0.5.1 : une icône de bisou reconnaissable
Lèvres rouges peintes soufflant un cœur rose, générées avec l'outil d'images
d'OpenAI, dans le cadre natif de WoW. Redémarrer le jeu pour charger la nouvelle
texture. Le fonctionnement des gestes reste identique.

Nouveautés 0.5.0 : chroniques, guildes et diagnostic

- Statistiques dans le livre (/gl stats) : bourreaux, victoires, antagonistes par solde négatif, amis par score, amis et menaces recroisés. Un clic ouvre la fiche.
- Guildes (/gl guildes) : nombre de rancunes personnelles et d'amis parmi les membres connus, morts et agressions. Cliquer une guilde permet de la marquer à surveiller, amie, ou d'ouvrir ses avis et notes. Les choix personnels restent prioritaires. Les avis hérités d'une guilde ne créent pas artificiellement de rancunes personnelles dans le classement. Les faits sans guilde connue restent non attribués ; une ancienne guilde enregistrée au moment des faits conserve ces événements.
- Bisou / crachat : deux boutons avec les cadres natifs de WoW, au-dessus du chat, sous les alertes. Clic sur un joueur ciblé : /kiss (+1) ou /spit (−1), avec le même délai de 30 secondes par sentiment que les macros. Un geste positif n'efface pas une dette PvP. Ctrl + glisser déplace les deux boutons ; position mémorisée et bouton de remise en place dans les réglages. Aucun geste n'est envoyé automatiquement. Désactivables dans les réglages.
- Rencontres distinctes : compteur démarré à cette version, pour les joueurs déjà suivis ou couverts par un avis de guilde. Une nouvelle rencontre demande plus de dix minutes sans observation ; chaque présence renouvelle le délai. Le rechargement ne compte pas deux fois. Horloges séparées par personnage, statistiques réunies dans ce livre de compte. Ce n'est ni une mesure de distance ni du temps passé ensemble, et aucun ancien passage n'est inventé.
- Diagnostic local (/gl traces) : les 200 dernières décisions de détection/alerte, avec la raison (identité absente, délai, ami du groupe, alerte désactivée, affichée, etc.). Répétitions limitées à une fois par 30 secondes ; effaçable et désactivable. Les noms de ce journal local sont privés. /gl debug produit la version anonymisée pour un signalement. Les données sont dans WTF/SavedVariables, jamais dans le code distribué. WoW écrit la sauvegarde lors d'un /reload ou d'une déconnexion normale.
- Test minimap intégré (/glprobe test, /glprobe stop) : contrôle expérimental sur un point immobile avec référence au survol, relecture sans survol et contrôle vide anti-cache. Le résultat sans noms est sauvegardé avec le build du client et visible dans Diagnostic. Ce test manuel n'est pas la fonctionnalité finale : aucun radar automatique ni changement automatique de pistage n'est activé. Un résultat négatif sur un point resté immobile invalide cette méthode dans cet essai. Un résultat positif isolé ne suffit pas à valider un radar en mouvement.

La précédente extension temporaire GrudgeLedgerProbe doit être retirée ou désactivée : le test est désormais inclus dans Grudge Ledger. Redémarrer le jeu après l'installation de cette version pour charger les nouveaux fichiers.

Les tests Lua vérifient la logique simulée, y compris une API fonctionnelle, vide, protégée, indisponible ou un cache trompeur. Ils ne prouvent pas que le client réel donne accès aux points de la minimap : les essais dans Forever restent nécessaires. Une absence de trace ne prouve pas l'absence du joueur dans le monde.

UTILISATION
Clic droit sur le portrait d'un joueur ou son nom dans le chat, puis survoler
« Grudge Ledger » : les actions s'ouvrent dans un sous-menu natif du jeu.
Choisir Ami, Méfiance, Ennemi, Automatique, un avis +1/-1, une note ou sa fiche.
Les actions sur la guilde sont regroupées dans son sous-menu « Guilde ».
Le bouton livre de la minimap ouvre le journal. La recherche est facultative.
Le bouton livre se place sur le bord de la minimap, en tenant compte de sa
taille. Le faire glisser permet de choisir son emplacement ; clic droit ouvre
les réglages. Après cette mise à jour graphique, redémarrer le jeu pour charger
aussi les nouvelles textures des icônes.
La fiche réunit les notes, les groupes partagés, les agressions et les morts PvP.
« Corriger le PvP » permet d'annuler un événement attribué à tort. Ses effets
disparaissent des compteurs et du classement automatique ; il reste marqué
« annulé » dans l'historique. Les notes et les choix personnels sont conservés.

FILTRES, RACE ET CLASSE
Dans le journal, choisir une relation (Tous, Amis, Méfiance, Ennemis), puis une
faction (Toutes, Alliance, Horde, Inconnue). Les deux filtres et la recherche se
combinent ; le compteur indique le nombre de fiches correspondantes. Une faction
Neutre fournie par le jeu reste connue et apparaît dans Toutes.
Chaque ligne affiche la faction, la race et la classe. Les icônes natives de race
et de classe sont utilisées si le client les fournit ; sinon un point
d'interrogation reste accompagné du libellé connu. La fiche affiche les libellés
complets. La liste conserve huit personnes par page pour rester compacte.
Les informations viennent du jeu, sans déduire la faction ni interdire de
combinaisons race/classe. Une ancienne fiche sans race se complète lors d'une
prochaine observation. Une information cachée ou indisponible ne remplace pas
une ancienne valeur connue. Notes et classements restent conservés.

MARQUEURS ET ALERTES
Cœur vert : ami. Œil orange : méfiance/agression.
Cœur brisé rouge : ennemi/rancune forte, notamment après une mort PvP.
Médaillon gris : personne connue devenue neutre. Aucun popup ni son pour les
neutres ; les inconnus et les anciennes fiches de groupe seules ne sont pas marqués.
Les icônes nécessitent les barres de noms du jeu. Le bouton des Réglages permet
d'activer le repérage (icônes + couleurs), hors combat, également avec /gl reperage.
Il active les barres des joueurs alliés, les barres ennemies et leur affichage
hors combat, puis les icônes et couleurs de Grudge Ledger. Il n'est pas exécuté
automatiquement au démarrage. Les simples noms flottants ne sont pas des barres
modifiables par l'addon. Portée et visibilité dépendent
du jeu : ce n'est pas un radar de toute la zone ni un détecteur de furtivité.
La coloration supplémentaire des noms est facultative, désactivée au départ.
Les alertes de proximité affichent le joueur et un souvenir, avec des sons
distincts. Les amis du groupe ou du raid ne déclenchent pas d'alerte.
Pour les autres amis : première rencontre, puis plus de dix minutes sans présence
observée avant une nouvelle alerte. Chaque recroisement repousse ce délai ; rester
ensemble ne relance jamais le popup. Le compteur est conservé après /reload et
séparé pour chacun de vos personnages. Une cible hors de portée ou une simple
présence distante dans le groupe ne compte pas comme une rencontre.
Les rancunes conservent un délai de trois minutes par défaut, les sons sont limités.
Elles apparaissent au-dessus du chat principal, avec une marge pour ses onglets
et les petits panneaux. Elles suivent sa position sans disparaître s'il est masqué.
Les membres d'une même guilde aperçus dans les six secondes sont regroupés
dans une alerte, avec leur nombre observé. Son clic ouvre la première fiche.
Les alertes individuelles et les agressions personnelles gardent la priorité.
Cliquer une alerte ouvre la fiche ; elle ne change jamais automatiquement la cible.

GUILDES ET HISTORIQUE PVP 0.4.6
La fiche conserve la dernière guilde connue. Une réponse vide, cachée ou en erreur
ne prouve pas un départ de guilde et n'efface plus cette information. Une nouvelle
guilde observée la remplace ; une guilde quittée peut donc rester indiquée comme
dernière guilde connue tant qu'aucune information fiable ne la remplace.
Les cibles, survols et barres de noms enrichissent les contacts existants, même
après la mort et hors combat. Un cache local de 256 observations maximum, valable
60 secondes, aide à retrouver la guilde d'un attaquant identifié par le récapitulatif.
Ce cache ne crée aucune fiche pour les simples passants et disparaît au rechargement.
Chaque nouvelle mort, victoire ou agression mémorise séparément la guilde, son
serveur et la date de son observation. L'historique indique quand il s'agit d'une
dernière information connue. Les événements anciens ou de guilde inconnue ne sont
jamais réattribués après coup, même si le joueur rejoint une autre guilde.
Les statistiques de guilde excluent
les événements annulés. Une même mort identifiée ne compte qu'une fois par guilde,
même avec plusieurs attaquants. Plusieurs guildes peuvent participer à la même mort : leurs totaux ne
s'additionnent pas pour calculer vos morts. Sans identifiant commun, aucun regroupement
des anciens événements n'est deviné.
Les classements de guildes sont disponibles depuis la version 0.5.0.

FINITION DU LIVRE 0.4.5
Le journal utilise le contour transparent de son illustration : l'ancienne
ombre rectangulaire noire a été retirée. Les boutons sur le cuir portent une
écriture dorée, ceux sur le parchemin une encre brune, avec un trait discret.
Guildes, Réglages, fermeture et Ajouter une note partagent ces styles ; les
états de survol, clic, désactivation et sélection restent distincts.
Aucune texture nouvelle ni donnée personnelle modifiée. /reload suffit.

RETOUR AU CALCUL AUTOMATIQUE 0.4.4
L'ancien bouton personnel « Neutre » remettait le score à zéro et le verrouillait,
même avec une dette PvP encore négative. Il devient « Automatique » dans le
journal et le menu du joueur. /gl auto fait la même chose ; /gl neutre reste un
alias compatible. Ce choix recalcule le solde à partir des rencontres PvP et
des gestes enregistrés, sans effacer l'historique ni les notes.
Les anciennes fiches verrouillées par « Neutre » repassent automatiquement à ce
calcul au chargement. Exemple : une mort (-10), un geste négatif (-1) et deux
victoires (+2) redonnent -9, donc Méfiance orange, pas Neutre.
Un vrai zéro obtenu par un avis manuel +1/-1 reste un choix personnel ; les
classements Ami, Méfiance et Ennemi restent prioritaires. Les règles de guilde
restent distinctes. « Automatique » n'impose donc jamais une couleur neutre.

SOLDE DE RANCUNE 0.4.2
Le classement automatique utilise les événements actifs : mort -10, agression -1,
victoire +1. Les gestes négatifs s'ajoutent
au solde. Exemple : une mort, un geste négatif et deux victoires donnent -9.
À -10 ou moins après une mort, le classement est Ennemi (rouge). De -9 à -1,
il reste Méfiance (orange), avec l'alerte de proximité. À 0, il devient Neutre.
Les gestes amicaux ne cachent pas une dette PvP encore négative. Les victoires
remboursent progressivement la dette sans créer d'amitié à elles seules.
Les classements Ami/Méfiance/Ennemi et avis manuels gardent leur priorité : ils ne sont pas effacés
par les victoires. Les notes et l'historique restent conservés. À la mise à jour,
les fiches automatiques sont recalculées à partir des compteurs et gestes existants.
Annuler un événement recalcule son effet ; /reload ne compte jamais deux fois.
La limite affichée de -100 ne supprime pas la dette réelle au-delà de ce seuil.

CAMARADERIE ET HISTORIQUE
Les gestes amicals que vous envoyez à un joueur ciblé (/kiss, /wink, /hug, /wave,
/thank, etc.) donnent +1. Les gestes négatifs (/rude, /insult, /taunt, etc.) donnent
-1. Les noms de commandes d'emote peuvent varier avec la langue du client.
Les gestes automatiques de même sens envers une personne sont limités à un
avis toutes les 30 secondes : alterner /kiss et /wink n'augmente pas ce rythme.
Les gestes positifs et négatifs ont des délais séparés. Les avis manuels +1/-1
restent immédiats et ne sont pas soumis à ce délai.
Seules vos demandes d'emotes sont observées : les emotes reçues ne modifient pas
votre journal. Cela enregistre votre intention, pas la réaction de l'autre joueur.
La camaraderie est bornée de -100 à +100 : positive = ami, 0 = neutre,
-1 à -9 = méfiance, -10 ou moins = ennemi. Les boutons directs changent le
classement immédiatement. Ami/Méfiance/Ennemi et les avis manuels restent prioritaires, même
après une emote. Les gestes seuls ne verrouillent pas le classement : un /spit
ne peut pas empêcher le passage en ennemi après un décès PvP. Les compteurs PvP
restent séparés de la camaraderie personnelle.

Forever peut masquer le journal de combat. Après un décès, l'addon consulte aussi
le récapitulatif natif de mort et attend au plus deux secondes s'il arrive en
retard. Les sources de dégâts accessibles sont enregistrées par GUID, même sans
avoir ciblé ces adversaires. Chaque adversaire identifié qui contribue à une mort reçoit une seule attribution, même si une créature porte le coup fatal. Les simples passants sont exclus ; les situations
ambiguës ou les données indisponibles peuvent toujours empêcher une attribution.
Une agression n'est comptée qu'une fois par adversaire et par combat. Les preuves
restent consultables et corrigeables. Les anciens décès manqués ne sont pas
reconstitués automatiquement après une mise à jour.

GUILDES
Le menu du joueur et la fenêtre Guildes permettent de classer une guilde entière
et de conserver une note. Les règles sont liées au royaume et au nom exact.
Les membres héritent du marqueur et de l'alerte. Le nom de la guilde indique la
raison. Un avis individuel explicite peut faire exception à la règle de guilde.
Une appartenance devenue inconnue n'est pas devinée ; les changements connus
sont actualisés lors des rencontres. Aucune guilde n'est préclassée.

COMMANDES (FACULTATIVES, UTILISABLES DANS UNE MACRO)
/gl                         ouvre/ferme le journal
/gl + Merci pour le donjon   avis positif sur le joueur ciblé
/gl - Mauvaise attitude     avis négatif sur le joueur ciblé
/gl ami                     classe immédiatement la cible comme amie
/gl mefiance                classe la cible en orange
/gl ennemi                  classe la cible en rouge
/gl auto                    revient au solde automatique, sans effacer la dette
/gl neutre                  alias de /gl auto
/gl note Super donjon !     ajoute une note sur la cible
/gl note                    ouvre l'éditeur de note pour la cible
/gl guilde mefiance         classe la guilde du joueur ciblé
/gl settings                ouvre les réglages
/gl reperage                active barres de noms, icônes et couleurs, hors combat
/gl bug                     prépare le lien pour signaler un bug (bouton « ! » des livres)
/gl debug                   ouvre le diagnostic copiable (également dans Réglages)
/grudges                    alias de /gl

CODE ET DONNÉES SÉPARÉS
Le dossier Interface/AddOns/GrudgeLedger contient uniquement le programme.
L'archive de distribution est vierge : aucun joueur, aucune guilde, aucune note.
Chaque compte conserve son journal, commun à ses personnages, dans :
  WTF/Account/<compte>/SavedVariables/GrudgeLedger.lua
WoW peut également créer un fichier .bak. Aucun échange entre joueurs n'est fait.
Pour partager l'addon, partager son dossier ou son ZIP, jamais le dossier WTF.
Pour sauvegarder uniquement le journal, quitter normalement WoW puis copier
GrudgeLedger.lua (et éventuellement son .bak). Le programme reste séparé.
Une mise à jour du dossier de l'addon ne supprime pas ce journal.
Le diagnostic se copie avec Ctrl+C. Il contient les versions, les disponibilités
d'API, les réglages techniques autorisés et le nombre d'erreurs conservées.
Il n'inclut pas les noms, guildes, notes, GUID, historiques ou erreurs brutes.
Rien n'est envoyé automatiquement.

CHOIX DE POLICE 0.4.3
Dans Réglages (/gl settings), cocher « Police classique (plus lisible) » pour
utiliser l'écriture native du chat dans les titres, les noms et les notes du
journal. Décocher rétablit la calligraphie grimoire. Les tailles, couleurs des
relations, notes et brouillons sont conservés. Le choix s'applique immédiatement
et reste sauvegardé pour le compte. Les fenêtres ouvertes ensuite le respectent.
Le style grimoire reste le choix initial. Aucun fichier de police ajouté.
Après installation de cette mise à jour, /reload suffit ; les changements de
police suivants se font directement depuis les réglages.

ÉCRITURE DE GRIMOIRE 0.4.1
Les titres, noms dans l’index et fiches utilisent les familles calligraphiques
natives de WoW (Morpheus pour l’alphabet latin). La lecture et la saisie des notes
utilisent QuestFont_Large à 15 pixels. Les boutons, filtres et petites indications
gardent leur police compacte. Les variantes natives prennent en charge les autres
alphabets ; aucun fichier de police ni addon supplémentaire n’est nécessaire.
Un /reload suffit à appliquer ce changement.

LIVRE OUVERT ET LISIBILITÉ 0.4.0
Deux pages de parchemin vieilli, une couverture en cuir cousu et des ferrures
discrètes remplacent les grands aplats du journal. L’index affiche toujours
l’icône et le libellé de relation, en encre sombre, avec une sélection ocre.
Le classement et l’ajout de note restent en haut ; avis +1/-1, guilde et correction
PvP passent au pied de la page. Les notes commencent plus haut dans la fiche.
Une nouvelle texture originale est incluse. Si elle manque après /reload,
quitter puis relancer WoW ; aucun redémarrage de l’ordinateur nécessaire.
Les fonds unis de secours préservent la lisibilité même sans les images.
Aucune modification des données personnelles ni des règles de suivi.

LISIBILITÉ ET COMPAGNONS DE GROUPE 0.3.1
Les fonds ont des couches explicites. Un fond uni reste présent sous le parchemin,
même quand sa texture n'est pas disponible : l'encre sombre reste lisible.
L'index affiche une icône et un libellé Ami/Méfiance/Ennemi/Neutre par personne.
Rejoindre un groupe n'ajoute plus les inconnus au journal. Les groupes partagés
sont suivis pour les contacts déjà enregistrés ou reconnus par un avis de guilde.
Les anciennes fiches constituées uniquement de groupes sont masquées sans être
effacées ; une ouverture explicite reste possible. Les avis, notes et historiques
PvP restent visibles, y compris les avis neutres choisis et les faits annulés.
Un /reload charge le correctif. Si une texture manque encore, quitter puis
relancer WoW ; il n'est pas nécessaire de redémarrer l'ordinateur.

PRÉSENTATION DU JOURNAL 0.3.0
Le journal prend la forme d'un livre ancien : index sombre, fiche sur parchemin,
encre brune, reliure bordeaux et illustration originale d'un livre ouvert.
Le nom, le classement et l'identité précèdent les actions. Les notes personnelles
apparaissent en premier. Les boutons signalent le classement actif, les fenêtres
secondaires partagent le même cadre et l'éditeur de notes utilise le parchemin.
L'inspiration artistique vient d'Overlord ; ses illustrations ne sont pas copiées.
Deux nouvelles textures sont incluses : redémarrer WoW si elles ne se chargent
pas après /reload. Les données personnelles et les règles de suivi sont conservées.

SUIVI DES ATTAQUES MULTIPLES 0.2.7
Ajout du récapitulatif de mort public de Forever, avec contrôle de fraîcheur,
données secrètes ignorées et déduplication. Suppression du blocage de toutes les
attributions lorsqu'il y avait plusieurs attaquants. Reprise des plaques déjà
visibles et du suivi après un rechargement en combat. Les noms Given-Realm ne
sont plus interprétés comme prénom + patronyme. Un avis issu de /spit ne bloque
plus le classement automatique PvP ; les vrais choix manuels sont conservés.

MARQUEURS ET NOMS NATIFS 0.2.6
Correction de l'ancrage lorsque Threat Plates masque son propre texte et laisse
afficher le nom natif de WoW, notamment en mode nom uniquement. Un ami du groupe
garde son cœur ; seules ses alertes de proximité sont supprimées. Le diagnostic
affiche les réglages des plaques alliées/ennemies pour distinguer une absence
de plaque d'un problème de rendu. Si les icônes manquent, utiliser /gl reperage
hors combat : les noms flottants sans plaque ne peuvent pas porter de marqueur.

FILTRES ET IDENTITÉS 0.2.5
Filtres de faction cumulables avec les relations, compteur de sélection, race
et classe avec icônes natives. Les observations partielles et les fusions de
fiches conservent des libellés cohérents. Une sélection masquée par les filtres
cesse d’être active ; une fiche identifiée plus précisément reste sélectionnée.

RENCONTRES ET ICÔNES 0.2.4
Les alertes amicales suivent désormais le temps sans présence observée, au lieu
du temps écoulé depuis le dernier popup. Aucun rappel pour un ami dans le groupe
ou le raid. Les nouveaux symboles cœur vert, œil orange et cœur brisé rouge
remplacent le bouclier, l'avertissement et le crâne. Redémarrer WoW pour charger
les nouvelles textures.

REPÉRAGE DES JOUEURS ALLIÉS 0.2.3
Le bouton utilise désormais le réglage des joueurs alliés de Forever, au lieu
de l'ancien réglage général. L'activation regroupe barres de noms, icônes et
coloration, via les Réglages ou /gl reperage. Une activation refusée par le jeu
est signalée. Ennemi donne le rouge ; Méfiance ou un simple avis -1 donne l'orange.
Les commandes françaises accentuées conservent leurs caractères sous Windows.

PLACEMENT DES ALERTES 0.2.2
Les alertes de rencontre quittent le centre pour se placer en bas à gauche,
au-dessus du chat principal. Sans fenêtre de chat native, elles utilisent un
emplacement fixe en bas à gauche. Elles restent limitées aux bords de l'écran.

AJUSTEMENT 0.2.1
Dans la minimap, le livre est désormais une illustration sans cercle intégré,
de 17–18 pixels dans le bouton standard de 31 pixels. Le fond et la bordure
dorée proviennent de l'interface native de WoW, comme pour les autres addons.
Le médaillon décoratif reste dans les en-têtes du journal.

PRÉSENTATION 0.2.0
Médaillon circulaire au livre rouge, thème grimoire sombre avec accents bordeaux
et or, boutons et sélections harmonisés. Les fenêtres et les alertes bénéficient
d'espacements et d'une hiérarchie visuelle plus clairs. Le contenu des notes et
le fonctionnement des classements sont conservés.

CORRECTIFS 0.1.2
Le menu clic droit ne contient plus qu'une entrée Grudge Ledger, ouvrant les
actions au survol. Les actions de guilde ont leur propre sous-menu.

CORRECTIFS 0.1.1
Les événements de vol de ressource ne sont plus interprétés comme des coups
fatals. Une demande de duel ignorée ne bloque plus durablement le suivi après
son délai d'attente et la sortie de combat. Les combats de duel longs restent
exclus tant que le combat continue. Sans signal confirmant le duel, le client
ne permet pas toujours de distinguer une invitation ignorée d'un duel accepté.

VALIDATION
Les tests automatisés Lua 5.1 et les relectures croisées couvrent les menus,
identités, classements, sauvegardes, marqueurs, sons, emotes, groupes et PvP.
Ils n'exécutent pas le client WoW : le rendu et les API effectives de Forever
doivent aussi être vérifiés en jeu. Aucun contrôle du jeu n'a été automatisé.
Protocole conseillé : classer une cible amie puis automatique, ajouter une note,
tester une emote, classer une guilde avec une exception personnelle, recharger
puis vérifier la conservation. Tester ensuite le PvP en conditions contrôlées.

Licence et crédits : voir LICENSE et CREDITS.txt.
